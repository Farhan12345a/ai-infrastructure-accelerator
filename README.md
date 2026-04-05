# AI Infrastructure Accelerator

**AI Infrastructure Accelerator** is an opinionated reference stack for shipping retrieval-augmented LLM workloads behind AWS: a **VPC** with public/private tiers, **ECS Fargate** serving an HTTP API behind an **Application Load Balancer**, **Amazon API Gateway (HTTP API)** as the edge with a **VPC link** into that ALB, and a **Python LangChain** agent that grounds answers with **OpenAI** and **Pinecone** vector search. Terraform modules stay small and composable; the agent and **LLM observability** helpers live beside the infra so you can iterate on prompts, retrieval, and cost without redeploying the whole network story every time.

The repo is built for engineers who want **production-shaped defaults**—NAT strategy toggles, explicit security group wiring for VPC link → ALB traffic, Container Insights–ready clusters, API access logs—not a toy single-file demo.

---

## Architecture

Traffic hits **API Gateway**, which forwards over a **VPC link** to the **ALB** in public subnets. The ALB targets **Fargate tasks** in **private subnets** (egress via **NAT**). The **LangChain agent** (run locally for development or packaged into the container you point `api_container_image` at) calls **OpenAI** for chat/completions and **Pinecone** for similarity search over your corpus.

```mermaid
flowchart LR
  subgraph Internet
    U[Clients]
  end

  subgraph AWS["AWS Cloud"]
    subgraph VPC["VPC"]
      subgraph Public["Public subnets"]
        APIGW[API Gateway HTTP API]
        VL[VPC Link ENIs]
        ALB[Application Load Balancer]
        NAT[NAT Gateway]
      end
      subgraph Private["Private subnets"]
        ECS[ECS Fargate tasks]
      end
      IGW[Internet Gateway]
    end

  U --> APIGW
  APIGW --> VL
  VL --> ALB
  ALB --> ECS
  ECS --> NAT
  NAT --> IGW
  IGW --> U
  end

  subgraph App["Application runtime"]
    Agent[LangChain agent]
    OAI[OpenAI API]
    PC[(Pinecone index)]
  end

  ECS -.->|your API image can host or call| Agent
  Agent --> OAI
  Agent --> PC
```

*Solid lines* are in-VPC / AWS-managed paths for the Terraform stack. *Dashed* lines represent where your **container** or **local process** runs the agent and reaches external APIs (OpenAI, Pinecone) over the internet from task or workstation.

---

## Features

- **Modular Terraform**: `modules/vpc`, `modules/ecs`, and `modules/api_gateway` with clear variables and outputs; root stack wires **ALB ingress from the VPC link security group** explicitly (not implied by `0.0.0.0/0`).
- **Fargate + ALB**: IP target groups, `awsvpc` networking, execution + task IAM roles, CloudWatch log group per service, configurable CPU/memory and desired count.
- **HTTP API v2**: Catch-all routes to the ALB integration, stage throttling, JSON access log format with integration/response latency fields.
- **RAG agent**: OpenAI tool-calling agent with a **retriever tool** backed by **Pinecone** (`from_existing_index`), environment-driven model and retrieval knobs.
- **Observability**: `LatencyLoggingHandler` (LangChain callbacks) plus `trace_llm_call` decorator and `request_id_ctx` for correlating logs across a request or CLI run.

---

## Tech stack

| Layer | Technology |
|--------|------------|
| IaC | Terraform **≥ 1.5**, AWS provider **~> 5.x** |
| Compute | **Amazon ECS** on **Fargate** |
| Load balancing | **Application Load Balancer** (HTTP listener → container port) |
| Edge | **Amazon API Gateway** HTTP API, **VPC link** |
| Networking | **VPC**, public/private subnets, **IGW**, **NAT** |
| Agent / RAG | **LangChain**, **langchain-openai**, **langchain-pinecone** |
| Models / vectors | **OpenAI** Chat + Embeddings APIs, **Pinecone** |
| Runtime | **Python 3.9+** (3.10+ recommended for newest LangChain resolves) |

---

## Prerequisites

- **AWS account** with credentials configured (`AWS_PROFILE` or env vars) for `terraform apply`.
- **Terraform** installed locally (**≥ 1.5**).
- **Python** **3.9+** and `pip` (virtualenv strongly recommended).
- **Pinecone** index already created, with **embedding dimension** matching your chosen OpenAI embedding model (e.g. `text-embedding-3-small` → **1536**).
- **OpenAI** API key with access to the chat and embedding models you configure.

---

## Installation and setup

### 1. Clone and enter the repository

```bash
git clone <your-fork-or-upstream-url> ai-infrastructure-accelerator
cd ai-infrastructure-accelerator
```

### 2. Python environment

```bash
python3 -m venv .venv
source .venv/bin/activate   # Windows: .venv\Scripts\activate
pip install --upgrade pip
pip install -r requirements.txt
```

### 3. Agent / local tooling environment file

```bash
cp .env.example .env
```

Edit `.env` with real keys and index name (see [Environment variables](#environment-variables)).

### 4. Terraform

```bash
cd /path/to/ai-infrastructure-accelerator
terraform init
# Optional: create terraform.tfvars with non-defaults (region, project_slug, container image, etc.)
terraform plan
terraform apply
```

After apply, note outputs such as **`http_api_endpoint`** (edge URL) and **`alb_dns_name`** (direct ALB checks). Uncomment and configure a remote **`backend "s3"`** in `main.tf` when you move past local state.

### 5. Default container image

The default **`api_container_image`** is **nginx:alpine** on **port 80** so the ALB health check can succeed without a custom build. Replace **image**, **`api_container_port`**, and **`api_health_check_path`** together when you deploy an API that embeds or proxies to the LangChain stack.

---

## Usage

### Run the LangChain agent (CLI)

From the repo root with `.env` populated and `PYTHONPATH` implicit via `-m`:

```bash
python -m langchain_agent.agent "What does our runbook say about rotating API keys?"
```

Stdin works if you omit the argument:

```bash
echo "Summarize the data retention policy" | python -m langchain_agent.agent
```

### Invoke programmatically

```python
from langchain_agent.agent import run_once, build_agent_executor

# One-shot (sets request_id context for logs)
answer = run_once("Who owns the customer PII classification process?")
print(answer)

# Or build once and reuse (e.g. in a long-lived worker)
executor = build_agent_executor()
result = executor.invoke({"input": "List steps from the incident response doc."})
print(result["output"])
```

### Attach LLM latency logging elsewhere

```python
import logging
from observability.monitor import LatencyLoggingHandler, new_request_id, request_id_ctx
from langchain_openai import ChatOpenAI

logging.basicConfig(level=logging.INFO)
request_id_ctx.set(new_request_id())

llm = ChatOpenAI(model="gpt-4o-mini", callbacks=[LatencyLoggingHandler(model_label="gpt-4o-mini")])
llm.invoke("Ping")
```

### Wrap non-LangChain calls

```python
from observability.monitor import trace_llm_call

@trace_llm_call(operation="custom_embed", model="text-embedding-3-small")
def embed_batch(texts: list[str]):
    ...
```

---

## Environment variables

All agent-side variables are documented in **`.env.example`**. Summary:

| Variable | Role |
|----------|------|
| **`OPENAI_API_KEY`** | Required. Authenticates OpenAI chat + embedding calls. |
| **`OPENAI_CHAT_MODEL`** | Chat model id (default `gpt-4o-mini`). |
| **`OPENAI_EMBEDDING_MODEL`** | Embedding model id; must match Pinecone index dimension. |
| **`OPENAI_TEMPERATURE`**, **`OPENAI_TIMEOUT_SEC`** | Sampling and client timeout. |
| **`PINECONE_API_KEY`** | Required for vector operations. |
| **`PINECONE_INDEX_NAME`** | Existing index name (`from_existing_index`). |
| **`PINECONE_NAMESPACE`** | Optional namespace; leave empty for default. |
| **`RAG_TOP_K`** | Retriever `k` (similarity search breadth). |
| **`AGENT_MAX_ITERATIONS`**, **`AGENT_SYSTEM_PROMPT`** | Agent executor limits and system instructions. |
| **`LANGCHAIN_VERBOSE`**, **`AGENT_RETURN_STEPS`** | Debugging and intermediate step visibility. |
| **`LOG_LEVEL`** | Standard library logging level for the CLI path. |

Terraform uses **root `variables.tf`** (e.g. `aws_region`, `project_slug`, `api_container_image`, `single_nat_gateway`)—not `.env`.

---

## Project layout

```
├── main.tf                 # Root stack: modules + VPC link → ALB rule
├── variables.tf
├── outputs.tf
├── modules/
│   ├── vpc/
│   ├── ecs/
│   └── api_gateway/
├── langchain_agent/
│   └── agent.py
├── observability/
│   └── monitor.py
├── requirements.txt
└── .env.example
```

---

## Contributing

1. **Issues first** for larger changes (network topology, new modules, breaking Terraform interfaces) so we align on blast radius and state migration.
2. **Small PRs**: one logical change per branch; keep Terraform plans reviewable.
3. **Terraform**: run `terraform fmt -recursive` and `terraform validate` before pushing; document any new variables/outputs in the README if they affect operators.
4. **Python**: match existing style; avoid silent broad `except`; keep agent and observability imports usable from repo root (`python -m langchain_agent.agent`).
5. **Security**: never commit `.env` or `.tfstate`; rotate keys if they were ever pasted into a PR.

---

## License

This project is licensed under the [MIT License](LICENSE).
