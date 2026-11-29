# AI Infrastructure Hands-On Tutorials

Progressive, runnable curriculum spanning single-node GPU container fundamentals, multi-tenant Kubernetes GPU clusters, LLM serving & disaggregated gateways, distributed FSDP2/5D/RLVR post-training, and production reliability, sandboxing, observability, and FinOps.

```mermaid
flowchart LR
    T0["Stage 0: Zero to GPU Container\nLinux cgroups, CDI & Kind"] --> P1["Phase 1: GPU Clusters\nCUDA/Triton, DRA GA, Kueue TAS & 3FS"]
    P1 --> P3["Phase 3: Fine-Tuning & RLVR\nFSDP2, 5D MoE, Async RL & OMS"]
    P3 --> P2["Phase 2: LLM Serving\nEPD, GAIE Go EPP, LMCache & MCP"]
    P2 --> P4["Phase 4: Reliability & FinOps\ngVisor Sandbox, Replay, OTel & Audits"]
    P4 --> CAP["Stage 5: End-to-End Capstone\nFull Phase 1 -> 3 -> 2 -> 4 Pipeline"]
```

---

## Learning Path by Stage (Basics -> Intermediate -> Advanced)

### Stage 0 — Foundations & Local Environment (Basics)

| Module | Focus | Key Labs |
| :--- | :--- | :--- |
| [00 — Zero to First GPU Container](00-zero-to-first-gpu-container.md) | Linux cgroups/namespaces, GPU device nodes, `nvidia-ctk` + CDI, Kind + Mock DCGM sandbox | `just check`, `just kind-up && just telemetry-up && just smoke-local` |

### Stage 1 — Phase 1: GPU Compute, Kubernetes Scheduling & AI Storage (Basics -> Advanced)

Track index: [Phase 1 Tutorials Index](../01-gpu-cluster-blueprint/tutorials/README.md)

| Level | Tutorial | Key Topics |
| :--- | :--- | :--- |
| **Basics** | [01 — Linux Kernel, CUDA & First Triton Kernel](../01-gpu-cluster-blueprint/tutorials/01-linux-cuda-first-kernel.md) | `sysctl`, 2 MiB HugePages, CDI, `vector_add.cu`, `@triton.jit` RMSNorm+RoPE, Roofline math, PCIe/XID labs |
| **Intermediate** | [02 — Kubernetes GPU Sharing, DRA GA, HAMi & Kueue TAS](../01-gpu-cluster-blueprint/tutorials/02-k8s-gpu-sharing-dra-kueue-tas.md) | 3-node Kind + Mock DCGM, MIG profiles, 4x/8x Time-Slicing, DRA `ComputeDomain`, HAMi fractional vGPU, Kueue `v1beta2` TAS |
| **Advanced** | [03 — High-Throughput AI Storage, Slinky, Tetragon eBPF & Chaos Drills](../01-gpu-cluster-blueprint/tutorials/03-storage-slinky-ebpf-failure-labs.md) | GPUDirect Storage (`gds_io_bench.py`) vs 3FS CRAQ/USRBIO, Slinky Slurm-on-K8s, Cilium Tetragon eBPF `.safetensors` tracing |

### Stage 2 — Phase 2: High-Throughput Inference, EPD & MCP Gateways (Basics -> Advanced)

Track index: [Phase 2 Tutorials Index](../02-llm-serving-stack/tutorials/README.md)

| Level | Tutorial | Key Topics |
| :--- | :--- | :--- |
| **Basics -> Intermediate** | [01 — Single-Node Serving, KV Math & Quantization](../02-llm-serving-stack/tutorials/01-single-node-serving-kv-quantization.md) | Prefill vs Decode, `kv_cache_planner.py`, vLLM V1, SGLang HiCache, `trtllm-serve` NVFP4, EAGLE-3, KEDA scaling |
| **Advanced** | [02 — Disaggregated EPD, LMCache/Mooncake & RFC 8707 MCP Gateways](../02-llm-serving-stack/tutorials/02-disaggregated-epd-lmcache-gateways.md) | Multimodal EPD, `kv_tier_simulator.py` (`L1->L2->L3`), NIXL push/pull, GAIE `v1` Go EPP, Semantic Cache, RFC 8707 MCP router |

### Stage 3 — Phase 3: Distributed Training, 5D MoE & Agentic RLVR (Basics -> Advanced)

Track index: [Phase 3 Tutorials Index](../03-distributed-finetuning/tutorials/README.md)

| Level | Tutorial | Key Topics |
| :--- | :--- | :--- |
| **Basics -> Intermediate** | [01 — Data Curation, Packing & FSDP2 LoRA](../03-distributed-finetuning/tutorials/01-data-curation-fsdp2-lora.md) | ShareGPT/Alpaca ingestion, MinHash-LSH dedup, Flash/FlexAttention packing, Qdrant/pgvector, $16\Psi$ vs LoRA, FSDP2 + MXFP8 |
| **Intermediate -> Advanced** | [02 — TorchTitan 5D, DeepEP & Async RLVR](../03-distributed-finetuning/tutorials/02-torchtitan-5d-deepep-async-rl.md) | `parallel_5d_planner.py`, DeepEP FP8 All-to-All, Ring vs Ulysses CP, Zephon elastic resume, `async_rl_sync.py`, `agentic_rlvr.py`, OMS rollback |

### Stage 4 — Phase 4: Reliability, Agent Sandboxes, OTel Eval Gates & FinOps (Basics -> Advanced)

Track index: [Phase 4 Tutorials Index](../04-production-reliability-finops/tutorials/README.md)

| Level | Tutorial | Key Topics |
| :--- | :--- | :--- |
| **Basics -> Advanced** | [01 — Spot Chaos, SDC Triage & Multi-Region Failover](../04-production-reliability-finops/tutorials/01-spot-chaos-sdc-failover.md) | IMDSv2 120s preemption, atomic `fsync` checkpoints, XID/SDC/NCCL RAS triage, multi-region Envoy circuit breakers |
| **Basics -> Advanced** | [02 — Agent Sandbox, OTel Eval Gates & FinOps Auditing](../04-production-reliability-finops/tutorials/02-agent-sandbox-otel-evals-finops.md) | K8s `agent-sandbox` (`gVisor` + IMDS `NetworkPolicy`), `durable_agent_runner.py`, `otel_genai_evaluator.py`, `goodput_idle_auditor.py` |

### Stage 5 — Cross-Phase Integration (Capstone)

| Module | Focus | Outcome |
| :--- | :--- | :--- |
| [05 — End-to-End Capstone Project](05-end-to-end-capstone-project.md) | Full Phase 1 -> 3 -> 2 -> 4 production lifecycle | Provision DRA/TAS/GDS storage -> 5D/RLVR fine-tune + OMS sign -> EPD/GAIE/LMCache/MCP serve -> `gVisor` sandbox + replay + OTel CI gate + FinOps audit |

---

## Learning Path by Engineering Role

| Role | Recommended Sequence | Core Focus |
| :--- | :--- | :--- |
| **GPU Platform / Infrastructure Engineer** | [00](00-zero-to-first-gpu-container.md) -> [P1-01](../01-gpu-cluster-blueprint/tutorials/01-linux-cuda-first-kernel.md) -> [P1-02](../01-gpu-cluster-blueprint/tutorials/02-k8s-gpu-sharing-dra-kueue-tas.md) -> [P1-03](../01-gpu-cluster-blueprint/tutorials/03-storage-slinky-ebpf-failure-labs.md) -> [P4-01](../04-production-reliability-finops/tutorials/01-spot-chaos-sdc-failover.md) -> [05](05-end-to-end-capstone-project.md) | Kernel/CDI, EKS 1.35 + DRA + Kueue TAS, HAMi/Slinky, GDS/3FS, Tetragon eBPF, XID/RAS triage |
| **LLM Inference / Serving Engineer** | [00](00-zero-to-first-gpu-container.md) -> [P2-01](../02-llm-serving-stack/tutorials/01-single-node-serving-kv-quantization.md) -> [P2-02](../02-llm-serving-stack/tutorials/02-disaggregated-epd-lmcache-gateways.md) -> [P4-01](../04-production-reliability-finops/tutorials/01-spot-chaos-sdc-failover.md) -> [P4-02](../04-production-reliability-finops/tutorials/02-agent-sandbox-otel-evals-finops.md) -> [05](05-end-to-end-capstone-project.md) | KV-cache math, vLLM V1/SGLang/NVFP4, EPD + LMCache/Mooncake, GAIE Go EPP, MCP gateway, multi-region failover |
| **Post-Training / Distributed ML Engineer** | [00](00-zero-to-first-gpu-container.md) -> [P1-01](../01-gpu-cluster-blueprint/tutorials/01-linux-cuda-first-kernel.md) -> [P3-01](../03-distributed-finetuning/tutorials/01-data-curation-fsdp2-lora.md) -> [P3-02](../03-distributed-finetuning/tutorials/02-torchtitan-5d-deepep-async-rl.md) -> [P4-01](../04-production-reliability-finops/tutorials/01-spot-chaos-sdc-failover.md) -> [05](05-end-to-end-capstone-project.md) | Data curation/packing, FSDP2 + MXFP8, 5D MoE + DeepEP + CP, Async RL weight sync, Agentic RLVR, OMS rollback |
| **AI SRE / Security & FinOps Engineer** | [00](00-zero-to-first-gpu-container.md) -> [P1-03](../01-gpu-cluster-blueprint/tutorials/03-storage-slinky-ebpf-failure-labs.md) -> [P2-02](../02-llm-serving-stack/tutorials/02-disaggregated-epd-lmcache-gateways.md) -> [P4-01](../04-production-reliability-finops/tutorials/01-spot-chaos-sdc-failover.md) -> [P4-02](../04-production-reliability-finops/tutorials/02-agent-sandbox-otel-evals-finops.md) -> [05](05-end-to-end-capstone-project.md) | Tetragon eBPF, RFC 8707 MCP security, `gVisor` `agent-sandbox`, durable replay, OTel GenAI eval gates, Goodput/idle GPU audits |

---

## Companion Conceptual & Architecture References

- [Mental Models Index (Analogies -> Equations -> Production)](../docs/mental-models/README.md)
- [Cross-Repository System Architecture Diagrams](../docs/portfolio/system-architecture-diagrams.md)
- [24-Week Structured Curriculum & Exit Criteria](../ROADMAP.md)
