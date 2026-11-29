# AI Infrastructure Mastery Roadmap (24-Week Engineering Curriculum)

Parent orchestration monorepo linking all four phase repositories (via git submodules) alongside cross-repository architecture diagrams, Nix development environment, and local-first Kind automation.

---

## Submodule Repositories

| Phase | Submodule Path | Standalone Repository | Core Deliverable |
| :--- | :--- | :--- | :--- |
| **Phase 1 (Weeks 1–6)** | `01-gpu-cluster-blueprint/` | [production-gpu-cluster-blueprint](https://github.com/shanmukha-sai-chinnam/production-gpu-cluster-blueprint) | OpenTofu 1.11 VPC + EKS 1.35 GPU pools (KMS + private endpoint), kernel/CUDA 12.9 tuning, MIG/time-slicing, DRA GA/`ComputeDomain`, Kueue `v1beta2` TAS, offline `mock-dcgm` Dockerfile, DCGM + Grafana, `@pytest.mark.gpu` CUDA/Triton parity |
| **Phase 2 (Weeks 7–12)** | `02-llm-serving-stack/` | [high-performance-llm-serving-stack](https://github.com/shanmukha-sai-chinnam/high-performance-llm-serving-stack) | vLLM V1, SGLang HiCache, Triton 25.12/TRT-LLM, FP8/NVFP4/AWQ, EAGLE-3, Dynamo/GAIE `v1` Go EPP (`epp-go`), LiteLLM & Envoy AI Gateway, offline `mock_engine` & `semantic-cache` Dockerfiles, KEDA |
| **Phase 3 (Weeks 13–18)** | `03-distributed-finetuning/` | [distributed-finetuning-pipeline](https://github.com/shanmukha-sai-chinnam/distributed-finetuning-pipeline) | KubeRay 2.43 / Ray Train v2, PyTorch FSDP2/MXFP8 + TorchTitan (`@pytest.mark.gpu` tests), VeRL GRPO/RLVR, sequence packing, non-root MinIO/S3 & Qdrant/pgvector, eval gate & OMS/Sigstore rollback |
| **Phase 4 (Weeks 19–24)** | `04-production-reliability-finops/` | [production-reliability-finops](https://github.com/shanmukha-sai-chinnam/production-reliability-finops) | Spot `ImdsSpotMonitor` + IMDSv2 termination DaemonSet, XID/NCCL RAS triage, active multi-region failover, NVFP4 FinOps, OTel GenAI + MCP spans, Sigstore, IMDS-blocking `NetworkPolicy` & guardrails |

---

## Architecture Overview

```mermaid
flowchart TB
    subgraph P1["1. GPU Cluster Blueprint (production-gpu-cluster-blueprint)"]
        P1A["OpenTofu 1.11 VPC & EKS 1.35 Pools"] --> P1B["Kernel Tuning, MIG, DRA GA / ComputeDomain & Kueue v1beta2 TAS"]
        P1B --> P1C["DCGM Exporter -> Prometheus & Grafana"]
    end

    subgraph P3["3. Distributed Fine-Tuning (distributed-finetuning-pipeline)"]
        P3A["MinIO S3, Sequence Packing & Qdrant / pgvector"] --> P3B["KubeRay / Ray Train v2 + FSDP2, TorchTitan & VeRL GRPO/RLVR"]
        P3B --> P3C["Eval Gate, OMS Sigstore & Atomic Registry Rollback"]
    end

    subgraph P2["2. LLM Serving Stack (high-performance-llm-serving-stack)"]
        P2A["LiteLLM / Envoy AI Gateway + GAIE v1 EPP + Semantic Cache"] --> P2B["vLLM V1 + Dynamo / SGLang HiCache / TRT-LLM NVFP4"]
        P2B --> P2C["KEDA Queue & KV-Cache Autoscaler"]
    end

    subgraph P4["4. Reliability, FinOps & Security (production-reliability-finops)"]
        P4A["ImdsSpotMonitor Checkpointer & XID/SDC/NCCL RAS Triage"]
        P4B["Multi-Region Active Failover & Unicode/MCP Guardrails"]
        P4C["OTel GenAI + MCP Spans -> Langfuse, Sigstore & Next-Gen FinOps"]
    end

    P3C -->|"OMS-Signed Weights"| P2B
    P1C -->|"Telemetry & Health"| P2C
    P4A -.->|"Preemption Recovery"| P3B
    P4B -->|"Protected Ingress"| P2A
    P4C -->|"Spans & Billing"| P2B
```

See [docs/portfolio/system-architecture-diagrams.md](docs/portfolio/system-architecture-diagrams.md) for the standalone diagram reference.

```
ai-infra/
├── 01-gpu-cluster-blueprint/           # Git submodule -> production-gpu-cluster-blueprint
├── 02-llm-serving-stack/               # Git submodule -> high-performance-llm-serving-stack
├── 03-distributed-finetuning/          # Git submodule -> distributed-finetuning-pipeline
├── 04-production-reliability-finops/   # Git submodule -> production-reliability-finops
├── docs/mental-models/                 # Beginner-to-advanced analogies & system mental models
├── docs/portfolio/                     # Cross-repository architecture diagrams
├── shared/scripts/                     # Local prerequisite verification & Kind E2E smoke automation
├── flake.nix & flake.lock              # Pinned Nix devShell (kind, kubectl, helm, kubeconform, opentofu, tflint, trivy, go, k6, locust, uv, just, alejandra)
├── justfile                            # Local cluster lifecycle, serving, Ray, Kind E2E, kube-validate, security-scan, test-gpu, and test-all recipes
├── pyproject.toml                      # Shared Python dependencies & [tool.pytest.ini_options] gpu marker
├── .trivyignore.yaml                   # Scoped Trivy exceptions (DS-0002 sample CUDA image, KSV-0009 IMDSv2 hop-limit=1 DaemonSet)
└── ROADMAP.md                          # 24-week structured curriculum, labs & exit criteria
```

---

## Tooling & Verification Matrix

| Check / Recipe | Tooling | Verified Coverage |
| :--- | :--- | :--- |
| `just check` | `verify-prerequisites.sh` | Verifies Docker, Kind, `kubectl`, Helm, `kubeconform`, `tofu`, `tflint`, `trivy`, `go`, `python3`, `uv`, `k6`, `locust`, `just`, `jq`, `yq` |
| `just tofu-fmt` | OpenTofu `fmt` | Recursive formatting verification across `01-gpu-cluster-blueprint/terraform/` |
| `just test-all` | `validate-workspace.py`, `ruff`, `alejandra`, `bash -n`, `go test -race`, `pytest` | 98 total tests: 4 Go EPP race tests (`epp-go`) + 94 Python `pytest` cases (90 passed on CPU, 4 `@pytest.mark.gpu` skipped cleanly without CUDA: 31 in Phase 1, 21 in Phase 2, 20 in Phase 3, 22 in Phase 4); 61 YAML manifests, 103 Markdown links, 15 Mermaid diagrams, 109 `ROADMAP.md` file references, 31 executable Python scripts |
| `just test-gpu` | `pytest -m gpu` | Runs the 4 `@pytest.mark.gpu` hardware tests (2 CUDA/Triton parity in Phase 1 + 2 FSDP2 `DTensor` in Phase 3) on GPU nodes |
| `just kube-validate` | `kubeconform -strict` | 99 Kubernetes resources across 43 files (72 Valid, 0 Invalid, 0 Errors, 27 Skipped non-K8s YAML/JSON overlays) |
| `just security-scan` | `trivy config` + `tflint` | Scans 50 config targets at `HIGH,CRITICAL` (`--exit-code 1` with scoped `.trivyignore.yaml`) + `tflint` on `01-gpu-cluster-blueprint/terraform` |
| `just kind-build-images` | `docker build` | Builds offline images from `local/mock-dcgm/Dockerfile`, `engines/mock_engine/Dockerfile`, and `gateways/semantic-cache/Dockerfile` |

---

## 80% Local-First Development & Verification

```bash
# 1. Clone with all submodules initialized
git clone --recursive https://github.com/shanmukha-sai-chinnam/ai-infra.git
cd ai-infra

# 2. Enter the hermetic Nix development shell and verify local binaries
nix develop
just check

# 3. Run workspace validation, lint, Go EPP race tests, Python test suites, K8s schema & security scans
just tofu-fmt
just test-all
just smoke-local
just kube-validate
just security-scan

# 4. Run CUDA/FSDP2 hardware-marked tests on a GPU host
just test-gpu

# 5. Spin up local Kind cluster, Mock DCGM telemetry, Serving stack, or KubeRay
just kind-up
just telemetry-up
just serving-up
just ray-up

# 6. Or run automated end-to-end Kind verification (supports offline pre-built images)
just kind-build-images
USE_LOCAL_IMAGES=true just kind-e2e
```

---

## Learning Guides & Mental Models

- [Mental Models Index (Beginner -> Intermediate -> Advanced)](docs/mental-models/README.md)
  - [01: GPU Compute, Networking & Clusters](docs/mental-models/01-gpu-compute-and-clusters.md)
  - [02: LLM Serving & Latency](docs/mental-models/02-llm-serving-and-latency.md)
  - [03: Distributed Training & Data Pipelines](docs/mental-models/03-distributed-training-and-data.md)
  - [04: Production Reliability, FinOps & Security](docs/mental-models/04-reliability-finops-and-security.md)
- [24-Week Structured Curriculum & Labs](ROADMAP.md)
