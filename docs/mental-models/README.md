# AI Infrastructure Mental Models (Beginner to Advanced)

A progressive reference mapping everyday analogies to production systems mechanics and exact implementations across the four repositories in `ai-infra`.

Each topic advances through three levels:
1. **Beginner**: Intuitive physical analogy explaining *why* the component exists.
2. **Intermediate**: How the mechanism operates under the hood and what breaks when misconfigured.
3. **Advanced**: Production edge cases, hardware ceilings, formulas, and links to working configurations in this workspace.

---

## Chapters

| Chapter | Phase Covered | Key Concepts |
| :--- | :--- | :--- |
| [01: GPU Compute & Clusters](01-gpu-compute-and-clusters.md) | Phase 1 (`01-gpu-cluster-blueprint`) | CPU vs GPU, Warps/Blocks, Roofline Model, HugePages, BBR/EFAv3/MNNVL, NVLink vs PCIe, NCCL Ring/Tree/NVLS, MIG vs Time-Slicing vs HAMi vGPU, K8s 1.35 DRA GA/`ComputeDomain`, Kueue `v1beta2` TAS, Slinky Slurm-on-K8s, GPUDirect Storage (`cuFile`)/3FS, Tetragon eBPF, DCGM |
| [02: LLM Serving & Latency](02-llm-serving-and-latency.md) | Phase 2 (`02-llm-serving-stack`) | Prefill (TTFT) vs Decode (TPOT), KV-Cache, PagedAttention, Continuous Batching, Chunked Prefill, RadixAttention/HiCache, FP8/NVFP4/AWQ, EAGLE-3 Speculative, Multimodal EPD, LMCache/Mooncake `L1->L2->L3` + NIXL Push/Pull, GAIE `v1` Go EPP, Semantic Cache, RFC 8707 MCP Gateway, KEDA |
| [03: Distributed Training & Data](03-distributed-training-and-data.md) | Phase 3 (`03-distributed-finetuning`) | DDP vs FSDP2 (`DTensor`/`DeviceMesh`), MXFP8, TorchTitan 5D Parallelism & DeepEP FP8 All-to-All, Ring vs Ulysses CP, Activation Checkpointing, LoRA/QLoRA, `torch.compile`, Ray Train v2 & `/dev/shm`, Zephon Elastic Resume, MinIO Sharding, Sequence Packing, HNSW Vector Indexes, VeRL GRPO/Agentic RLVR & Async RL Sync, OMS/Sigstore & Rollback |
| [04: Reliability, FinOps & Security](04-reliability-finops-and-security.md) | Phase 4 (`04-production-reliability-finops`) | Spot `ImdsSpotMonitor` 120s Preemption & `fsync` Flushing, Temporal-Style Durable Replay, K8s `agent-sandbox` (`gVisor` + IMDS Isolation), XID Severity/SDC/NCCL RAS, Active Multi-Region Failover, Goodput/MFU & Idle-GPU Audits, Next-Gen NVFP4 FinOps, OTel GenAI `gen_ai.evaluation.result` CI Gates + MCP Spans, Unicode/MCP Guardrails, `safetensors` & Sigstore Provenance |

---

## Companion Hands-On Tracks

Pair each mental model chapter with the runnable tutorials and capstone:
- [Master Tutorials Index (Stage 0 -> Phase 1–4 -> Capstone)](../../tutorials/README.md)
- [00 — Zero to First GPU Container & Local Sandbox](../../tutorials/00-zero-to-first-gpu-container.md)
- [05 — End-to-End Capstone Project (Phase 1 -> 3 -> 2 -> 4)](../../tutorials/05-end-to-end-capstone-project.md)
