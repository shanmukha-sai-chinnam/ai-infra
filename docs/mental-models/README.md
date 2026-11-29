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
| [01: GPU Compute & Clusters](01-gpu-compute-and-clusters.md) | Phase 1 (`01-gpu-cluster-blueprint`) | CPU vs GPU, Warps/Blocks, Roofline Model, HugePages, BBR/EFAv3/MNNVL, NVLink vs PCIe, NCCL Ring/Tree/NVLS, MIG vs Time-Slicing, K8s 1.35 DRA GA/`ComputeDomain`, Kueue `v1beta2` TAS, DCGM |
| [02: LLM Serving & Latency](02-llm-serving-and-latency.md) | Phase 2 (`02-llm-serving-stack`) | Prefill (TTFT) vs Decode (TPOT), KV-Cache, PagedAttention, Continuous Batching, Chunked Prefill, RadixAttention/HiCache, FP8/NVFP4/AWQ, EAGLE-3 Speculative, Dynamo/GAIE `v1` Disaggregation, Semantic Cache, KEDA |
| [03: Distributed Training & Data](03-distributed-training-and-data.md) | Phase 3 (`03-distributed-finetuning`) | DDP vs FSDP2 (`DTensor`/`DeviceMesh`), MXFP8, TorchTitan, Activation Checkpointing, 4D Parallelism, LoRA/QLoRA, `torch.compile`, Ray Train v2 & `/dev/shm`, MinIO Sharding, Sequence Packing, HNSW Vector Indexes, VeRL GRPO/RLVR, OMS/Sigstore & Rollback |
| [04: Reliability, FinOps & Security](04-reliability-finops-and-security.md) | Phase 4 (`04-production-reliability-finops`) | Spot `ImdsSpotMonitor` 120s Preemption & `fsync` Flushing, XID Severity/SDC/NCCL RAS, Active Multi-Region Failover, Next-Gen NVFP4 FinOps, OTel GenAI + MCP Spans, Unicode/MCP Guardrails, `safetensors` & Sigstore Provenance |
