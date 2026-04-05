"""
Lightweight LLM observability without pulling in a full APM stack.

- `LatencyLoggingHandler` plugs into LangChain’s callback system (token usage + wall time).
- `trace_llm_call` is a generic decorator for non-LangChain clients or thin wrappers.

Logs are plain structured key=value lines so CloudWatch Logs Insights / Loki parses them easily.
"""

from __future__ import annotations

import functools
import logging
import time
import uuid
from contextvars import ContextVar
from typing import Any, Callable, Optional, TypeVar

from langchain_core.callbacks import BaseCallbackHandler
from langchain_core.outputs import LLMResult

logger = logging.getLogger("llm.observability")

# Carried across async boundaries in the same task; set per HTTP request or CLI invocation.
request_id_ctx: ContextVar[Optional[str]] = ContextVar("request_id", default=None)

F = TypeVar("F", bound=Callable[..., Any])


def new_request_id() -> str:
    return str(uuid.uuid4())


def _rid() -> str:
    return request_id_ctx.get() or "-"


def _extract_token_usage(llm_result: LLMResult) -> dict[str, int]:
    """Normalize provider-specific usage blobs into integers we can chart."""
    out: dict[str, int] = {}
    if not llm_result.llm_output:
        return out
    usage = llm_result.llm_output.get("token_usage") or llm_result.llm_output.get("usage")
    if not isinstance(usage, dict):
        return out
    for key in ("prompt_tokens", "completion_tokens", "total_tokens"):
        val = usage.get(key)
        if isinstance(val, int):
            out[key] = val
    return out


class LatencyLoggingHandler(BaseCallbackHandler):
    """
    Hooks `on_llm_start` / `on_llm_end` to emit one line per completion.

    Works for ChatOpenAI and most LangChain chat models that funnel through the LLM interface.
    """

    def __init__(self, model_label: str) -> None:
        self.model_label = model_label
        self._starts: dict[str, float] = {}

    def on_llm_start(self, serialized: dict[str, Any], prompts: list[str], *, run_id, **kwargs: Any) -> None:
        self._starts[str(run_id)] = time.perf_counter()

    def on_llm_end(self, response: LLMResult, *, run_id, **kwargs: Any) -> None:
        key = str(run_id)
        start = self._starts.pop(key, None)
        elapsed_ms = (time.perf_counter() - start) * 1000 if start is not None else -1.0

        usage = _extract_token_usage(response)
        generations = response.generations or []
        finish_reasons = []
        for gen_list in generations:
            for g in gen_list:
                fr = getattr(g, "generation_info", None) or {}
                if isinstance(fr, dict) and fr.get("finish_reason"):
                    finish_reasons.append(str(fr["finish_reason"]))

        logger.info(
            "llm_call_complete model=%s request_id=%s elapsed_ms=%.2f prompt_tokens=%s "
            "completion_tokens=%s total_tokens=%s finish_reasons=%s",
            self.model_label,
            _rid(),
            elapsed_ms,
            usage.get("prompt_tokens", ""),
            usage.get("completion_tokens", ""),
            usage.get("total_tokens", ""),
            ",".join(finish_reasons) if finish_reasons else "",
        )

    def on_llm_error(self, error: BaseException, *, run_id, **kwargs: Any) -> None:
        self._starts.pop(str(run_id), None)
        logger.exception(
            "llm_call_error model=%s request_id=%s err=%s",
            self.model_label,
            _rid(),
            error,
        )


def trace_llm_call(
    *,
    operation: str,
    model: Optional[str] = None,
) -> Callable[[F], F]:
    """
    Decorator for `def call_vendor(...)` style functions.

    Example:
        @trace_llm_call(operation="embed_batch", model="text-embedding-3-small")
        def embed(texts: list[str]) -> list[list[float]]:
            ...
    """

    def decorator(func: F) -> F:
        @functools.wraps(func)
        def wrapper(*args: Any, **kwargs: Any) -> Any:
            start = time.perf_counter()
            try:
                return func(*args, **kwargs)
            finally:
                elapsed_ms = (time.perf_counter() - start) * 1000
                logger.info(
                    "llm_wrapped_call operation=%s model=%s request_id=%s elapsed_ms=%.2f",
                    operation,
                    model or "",
                    _rid(),
                    elapsed_ms,
                )

        return wrapper  # type: ignore[return-value]

    return decorator
