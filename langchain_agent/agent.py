"""
RAG-facing agent: OpenAI tool-calling model + Pinecone-backed retrieval.

Run from repo root after copying .env.example → .env and filling keys:

    python -m langchain_agent.agent "What changed in the Q3 data retention policy?"
"""

from __future__ import annotations

import argparse
import logging
import os
import sys
from typing import Any, List, Optional

from dotenv import load_dotenv
from langchain.agents import AgentExecutor, create_tool_calling_agent
from langchain_core.prompts import ChatPromptTemplate, MessagesPlaceholder
from langchain_core.tools import tool
from langchain_openai import ChatOpenAI, OpenAIEmbeddings
from langchain_pinecone import PineconeVectorStore

# Re-use the same handler type the service would mount in production.
from observability.monitor import LatencyLoggingHandler, new_request_id, request_id_ctx

load_dotenv()

logger = logging.getLogger(__name__)


def _require_env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value


def _build_vector_store() -> PineconeVectorStore:
    """
    Assumes the index already exists and was populated with the same embedding model
    dimensionality (text-embedding-3-small → 1536). Mismatch fails at query time with
    a Pinecone 4xx, not at import time.
    """
    embeddings = OpenAIEmbeddings(
        model=os.environ.get("OPENAI_EMBEDDING_MODEL", "text-embedding-3-small"),
    )

    index_name = _require_env("PINECONE_INDEX_NAME")
    namespace = os.environ.get("PINECONE_NAMESPACE", "").strip() or None

    kwargs: dict[str, Any] = {
        "index_name": index_name,
        "embedding": embeddings,
    }
    if namespace is not None:
        kwargs["namespace"] = namespace

    return PineconeVectorStore.from_existing_index(**kwargs)


def build_agent_executor() -> AgentExecutor:
    llm = ChatOpenAI(
        model=os.environ.get("OPENAI_CHAT_MODEL", "gpt-4o-mini"),
        temperature=float(os.environ.get("OPENAI_TEMPERATURE", "0.1")),
        timeout=int(os.environ.get("OPENAI_TIMEOUT_SEC", "120")),
    )

    # `similarity_score_threshold` is nicer for precision but not every store version exposes it
    # the same way; cap K and post-filter in the tool if you need hard score cutoffs.
    retriever = _build_vector_store().as_retriever(
        search_kwargs={"k": int(os.environ.get("RAG_TOP_K", "8"))},
    )

    @tool
    def search_internal_corpus(query: str) -> str:
        """
        Search the company knowledge index (policies, runbooks, product copy).
        Use for anything that is not generic world knowledge or when the user cites internal names.
        """
        docs = retriever.invoke(query)
        if not docs:
            return "No matching internal documents passed the relevance threshold."
        parts: list[str] = []
        for i, doc in enumerate(docs, start=1):
            src = doc.metadata.get("source") or doc.metadata.get("file_path") or "unknown"
            parts.append(f"[{i}] ({src})\n{doc.page_content}")
        return "\n\n---\n\n".join(parts)

    system_preamble = os.environ.get(
        "AGENT_SYSTEM_PROMPT",
        "You answer clearly and cite which retrieved snippets you used. "
        "If retrieval returns nothing useful, say so and answer from general knowledge only when safe.",
    )

    prompt = ChatPromptTemplate.from_messages(
        [
            ("system", system_preamble),
            ("human", "{input}"),
            MessagesPlaceholder("agent_scratchpad"),
        ]
    )

    tools = [search_internal_corpus]
    agent = create_tool_calling_agent(llm, tools, prompt)

    callback = LatencyLoggingHandler(model_label=os.environ.get("OPENAI_CHAT_MODEL", "gpt-4o-mini"))

    return AgentExecutor(
        agent=agent,
        tools=tools,
        verbose=os.environ.get("LANGCHAIN_VERBOSE", "").lower() in ("1", "true", "yes"),
        max_iterations=int(os.environ.get("AGENT_MAX_ITERATIONS", "12")),
        return_intermediate_steps=os.environ.get("AGENT_RETURN_STEPS", "").lower()
        in ("1", "true", "yes"),
        callbacks=[callback],
    )


def run_once(question: str) -> str:
    ctx_token = request_id_ctx.set(new_request_id())
    try:
        executor = build_agent_executor()
        result = executor.invoke({"input": question})
        out = result.get("output")
        if not isinstance(out, str):
            return str(out)
        return out
    finally:
        request_id_ctx.reset(ctx_token)


def main(argv: Optional[List[str]] = None) -> int:
    logging.basicConfig(
        level=os.environ.get("LOG_LEVEL", "INFO"),
        format="%(asctime)s %(levelname)s %(name)s %(message)s",
    )

    parser = argparse.ArgumentParser(description=__doc__ or "")
    parser.add_argument("question", nargs="?", help="Single-shot question; stdin used if omitted.")
    args = parser.parse_args(argv)

    q = args.question
    if not q:
        q = sys.stdin.read().strip()
    if not q:
        parser.print_help()
        return 2

    try:
        print(run_once(q))
    except Exception:
        logger.exception("agent.run_failed")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
