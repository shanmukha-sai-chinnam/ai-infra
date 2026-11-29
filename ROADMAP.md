# AI Infrastructure Mastery Roadmap (24-Week / 6-Month Curriculum)

A milestone-driven, self-paced 24-week engineering curriculum organized into four 6-week phases. Every phase maps directly to a standalone GitHub repository linked as a submodule inside `ai-infra`.

---

## Guiding Principles

1. **80% Local-First / 20% Cloud Validation**:
   - Build and test Kubernetes topologies, Prometheus/DCGM scraping, LiteLLM/Envoy routing, semantic caching, KEDA scaling, Ray pipelines, and registry gates locally inside Kind and Docker before provisioning cloud GPUs.
   - Reserve cloud GPU spend strictly for focused end-of-phase validation sprints (target cap: `\$100–\$150` total across all 4 phases using ephemeral Spot instances and `tofu destroy`).
2. **First-Principles Mechanics + Working Code**:
   - Every topic pairs hardware/systems math (Roofline intensity, KV-cache sizing, ZeRO-3 communication volume, token economics) with runnable configs, benchmarks, and automated `pytest` verification.
3. **Gate Advancement on Verification**:
   - Advance to the next week only after running the lab commands and passing the week's exit criteria.
4. **Intuition Before Equations**:
   - Start each phase with the beginner-to-advanced analogies in [docs/mental-models/](docs/mental-models/README.md) and hands-on labs in [tutorials/](tutorials/README.md) before reading raw Kubernetes/OpenTofu/PyTorch implementations.

---

## Curriculum Matrix (4 Phases / 24 Weeks)

| Phase | Duration | Submodule Repository | Core Stack | Milestone Deliverable |
| :--- | :--- | :--- | :--- | :--- |
| **Phase 1: GPU Compute, Linux, Networking & Kubernetes** | Weeks 1–6 | [01-gpu-cluster-blueprint](01-gpu-cluster-blueprint/) | Linux sysctl/HugePages, CUDA 12.9, Roofline, `nvidia-ctk`/CDI, NVLink/MNNVL/EFAv3, K8s 1.35 GPU Operator (MIG, Time-Slicing, HAMi vGPU), DRA GA/`ComputeDomain`, Kueue `v1beta2` TAS, Slinky Slurm-on-K8s, GPUDirect Storage/3FS, Tetragon eBPF, OpenTofu 1.11, DCGM + Prometheus + Grafana | Multi-tenant OpenTofu + EKS 1.35 GPU cluster blueprint with DRA/Kueue TAS, GDS/3FS, Slinky & DCGM telemetry |
| **Phase 2: High-Throughput Inference & Serving** | Weeks 7–12 | [02-llm-serving-stack](02-llm-serving-stack/) | vLLM V1 (`0.15`), SGLang HiCache & Multimodal EPD, Triton `25.12` + TRT-LLM, FP8/NVFP4/AWQ, EAGLE-3 Speculative, LMCache + Mooncake `L1->L2->L3`, Dynamo/GAIE `v1` + Go EPP, Envoy AI Gateway + RFC 8707 MCP Gateway, Semantic Cache, KEDA, Locust/k6 | Multi-engine LLM serving stack benchmarked for p50/p95/p99 TTFT, TPOT, ITL, KV tiering & SLO Goodput |
| **Phase 3: Distributed Training, Ray & Post-Training Pipelines** | Weeks 13–18 | [03-distributed-finetuning](03-distributed-finetuning/) | PyTorch FSDP2 (`DTensor`/`DeviceMesh`), TorchTitan 5D/DeepEP & Ring/Ulysses CP, `torch.compile`, LoRA/QLoRA, Zephon elastic resume, Async RL + VeRL GRPO/Agentic RLVR, Ray Train v2 / KubeRay (`2.43`), MinIO/S3, Qdrant/pgvector, Eval Gate, OMS/Sigstore & Rollback | End-to-end Ray Train v2 pipeline, 5D/RLVR post-training, vector ingestion, and OMS-signed atomic registry rollback |
| **Phase 4: Production Reliability, FinOps, Security & Portfolio** | Weeks 19–24 | [04-production-reliability-finops](04-production-reliability-finops/) | Spot `ImdsSpotMonitor` + SIGTERM async checkpointing, Temporal-style durable replay, K8s `agent-sandbox` (`gVisor`), Multi-region Envoy failover, XID/SDC/NCCL RAS triage, NVFP4 & Goodput/Idle FinOps, OTel GenAI `gen_ai.evaluation.result` CI gate + MCP spans, Unicode/MCP Guardrails, Sigstore | Production hardening suite, agent sandboxes, OTel eval gates, FinOps audits, and system design mastery |

---

## Phase 1: GPU Compute, Linux, Networking & Kubernetes (Weeks 1–6)

Repository: `01-gpu-cluster-blueprint/` (`production-gpu-cluster-blueprint`)

### Week 1: GPU Hardware Architecture, Roofline Model & CUDA Fundamentals
- **Core Concepts**:
  - Streaming Multiprocessors (SMs), Warps (32 threads), Thread Blocks, Grids, Shared Memory vs Global HBM, Tensor Cores.
  - Roofline Model: Arithmetic Intensity ($\text{FLOPs}/\text{byte}$) vs H100/A100 ridge point; distinguishing compute-bound GEMMs from memory-bandwidth-bound elementwise/decode kernels.
  - Profiling fundamentals with `nsys` (timeline launch bubbles, DataLoader stalls) and `ncu` (warp stall reasons, occupancy).
- **Hands-On Lab**:
  - Read `01-gpu-cluster-blueprint/docs/profiling-and-nccl-internals.md` and `system/cuda/vector_add.cu`, and run `system/triton/fused_rmsnorm_rope.py` to inspect Roofline HBM traffic reduction and RMSNorm+RoPE parity.
  - Audit local environment via `just check`. On a GPU host, compile and run `system/cuda/Dockerfile` (`cuda_vector_add`) to measure effective HBM bandwidth.
- **Exit Criteria**: Compute the H100 ridge point (`~295 FLOPs/byte`) by hand and explain why batch-1 decode sits on the memory-bandwidth ceiling.

### Week 2: Linux Kernel Tuning, Container Runtime & CDI
- **Core Concepts**:
  - Linux virtual memory (`vm.swappiness=1`, `vm.max_map_count` for `mmap` safetensors, THP `madvise` vs `always` compaction jitter, explicit 2 MiB HugePages).
  - High-throughput TCP buffers (`128 MiB` `rmem_max`/`wmem_max`, BBR + `fq` qdisc, `tcp_slow_start_after_idle=0`, `numa_balancing=0`).
  - NVIDIA Container Toolkit (`nvidia-ctk`) and Container Device Interface (CDI) specs (`/etc/cdi/nvidia.yaml`) decoupling driver libraries from app images.
- **Hands-On Lab**:
  - Inspect `system/sysctl/99-ai-gpu-node.conf`, run `DRY_RUN=true bash system/hugepages/setup-hugepages.sh` and `DRY_RUN=true bash system/nvidia-ctk/configure-containerd.sh`.
  - Run `bash -n` syntax checks and review `docs/kernel-and-cuda-tuning.md`.
- **Exit Criteria**: Explain why `vm.max_map_count` and `THP=madvise` prevent inference tail-latency spikes and safetensors load failures.

### Week 3: Multi-Node GPU Topology, NVLink, RDMA & NCCL Collectives
- **Core Concepts**:
  - Intra-node interconnects (PCIe Gen4/Gen5 vs NVLink 4/5 / NVSwitch 900–1800 GB/s) and NUMA socket affinity.
  - Inter-node RDMA (`RoCEv2`, InfiniBand, AWS EFAv3/v4 `efa-only` multi-card + GPUDirect RDMA `NCCL_NET_GDR_LEVEL=5`, MNNVL cliques) bypassing OS kernel copies.
  - NCCL 2.23+ `AllReduce`, `AllGather`, and `ReduceScatter` using Ring ($2(N-1)$ bandwidth-optimal) vs Tree ($O(\log N)$ latency-optimal) and NVLS (`NCCL_NVLS_ENABLE=1`) algorithms.
- **Hands-On Lab**:
  - Inspect `system/cuda/audit_gpu_topology.sh` and `k8s/workloads/nccl-allreduce-test.yaml`.
  - Review how `aws_security_group_rule.intra_vpc_nccl`, `efa_network_cards`, and `enable_efa` wire intra-VPC RDMA traffic in Terraform (`terraform/modules/gpu-node-pool/main.tf`).
- **Exit Criteria**: Trace the exact ring communication cost of an `AllReduce` across 8 GPUs and explain why `TP` stays intra-node or inside an MNNVL `ComputeDomain`.

### Week 4: Kubernetes 1.35 GPU Scheduling — Exclusive, MIG, Time-Slicing, DRA GA & Kueue v1beta2
- **Core Concepts**:
  - NVIDIA GPU Operator DaemonSets (open kernel module driver, CDI enabled, GFD, device plugin, MIG manager, DCGM exporter).
  - Hardware MIG partitioning (`1g.10gb`, `2g.20gb`, `3g.40gb`) vs software time-slicing (`replicas: 4`, `failRequestsGreaterThanOne: true`) vs MPS.
  - **Kubernetes 1.35 DRA GA (`resource.k8s.io/v1`)**, `GpuConfig` (`resource.nvidia.com/v1beta1`), & **NVIDIA `ComputeDomain` + IMEX**: Replacing opaque integer device counts with CEL selectors (`architecture == "Blackwell"`), `blackwell-nvl72-gpu-claim`, NVSwitch-island constraints, and `blackwell-mnnvl-nccl-probe` Indexed Jobs.
  - Why default `kube-scheduler` deadlocks multi-pod distributed jobs, and how **Kueue `kueue.x-k8s.io/v1beta2`** solves it with gang scheduling, Topology-Aware Scheduling (TAS via `datacenter-nvlink-topology`), `deviceClassMappings` DRA quota accounting, `ClusterQueue`, and `PriorityClass` preemption.
- **Hands-On Lab**:
  - Inspect `k8s/mig-config.yaml`, `k8s/timeslicing-config.yaml`, `k8s/resource-quotas.yaml`, `k8s/kueue-gang-scheduling.yaml`, `k8s/dra-gpu-resourceclaim.yaml`, and `k8s/workloads/mig-tenant-pods.yaml`.
  - Spin up local 3-node Kind cluster (`just kind-up`) and verify node labels/taints behavior.
- **Exit Criteria**: Choose between MIG, Time-Slicing, and Exclusive/DRA-claimed GPU for three different tenant SLA profiles and justify fault-isolation boundaries.

### Week 5: Modular Infrastructure as Code (OpenTofu 1.11 / Terraform)
- **Core Concepts**:
  - Multi-AZ VPC design (`single_nat_gateway` toggle for multi-AZ NAT HA in prod), S3 Gateway VPC Endpoint, and VPC Interface Endpoints (`ecr.api`, `ecr.dkr`, `sts`, `logs`) to eliminate `$0.045/GB` NAT Gateway egress fees for weights and checkpoints.
  - Separating CPU system pools from tainted `ON_DEMAND` (`nvidia.com/gpu=present:NoSchedule`) and `SPOT` (`nvidia.com/gpu=spot:NoSchedule`) node pools, with EKS 1.35 `access_config` (`API_AND_CONFIG_MAP`) and `eks-pod-identity-agent` alongside IRSA (`terraform/irsa.tf`).
  - Launch template hardening: IMDSv2 (`hop_limit=2` for DaemonSet metadata access), `gp3` 6000 IOPS NVMe, EFAv3/v4 multi-card NICs, and boot-time sysctl parity.
- **Hands-On Lab**:
  - Inspect `terraform/versions.tf` (OpenTofu native `use_lockfile = true` S3 state locking), `terraform/main.tf`, `terraform/modules/vpc/main.tf`, `terraform/modules/gpu-node-pool/main.tf`, and `terraform/envs/{dev,prod}.tfvars`.
  - Run `just tofu-check` (`tofu fmt -check -recursive && tofu init -backend=false && tofu validate`).
- **Exit Criteria**: Explain how `terraform/envs/dev.tfvars` caps spend while sharing identical module invariants with `terraform/envs/prod.tfvars`.

### Week 6: DCGM Telemetry, Node Problem Detector & Phase 1 Cloud Sprint
- **Core Concepts**:
  - DCGM hardware metrics: `DCGM_FI_DEV_GPU_UTIL`, `DCGM_FI_DEV_FB_USED/FREE`, `DCGM_FI_DEV_GPU_TEMP`, `DCGM_FI_DEV_POWER_USAGE`, `DCGM_FI_DEV_XID_ERRORS`, `DCGM_FI_PROF_NVLINK_TX_BYTES`, `DCGM_FI_PROF_PCIE_RX/TX_BYTES`.
  - Model-aware power-cap throttling (`GPUPowerCapThrottling`), Node Problem Detector `v1.37.0` (`k8s/node-problem-detector-gpu.yaml`) fatal vs contained ECC XID rules, and production alert thresholds (`>82C` thermal, `>95%` VRAM OOM risk, `<5%` util idle waste).
- **Hands-On Lab**:
  - Run `just telemetry-up` in Kind, verify Mock DCGM (`local/mock-dcgm/exporter.py`, including `NVIDIA H200-SXM-141GB` and `NVIDIA B200-SXM-192GB` profiles) scrapes in Prometheus (`:9090`), and import `k8s/telemetry/grafana-gpu-dashboard.json` into Grafana (`:3000`).
  - Run `just test` inside `01-gpu-cluster-blueprint` (`tests/validate_manifests.sh` across 18 YAML manifests + `pytest`, including `tests/test_triton_kernel.py` and `@pytest.mark.gpu` parity checks in `tests/test_gpu_runtime.py`), or build the offline `local/mock-dcgm/Dockerfile`.
  - *(Optional 20% Cloud Sprint)*: Provision ephemeral dev pool for 2 hours, run `system/cuda/audit_gpu_topology.sh` + `k8s/workloads/gpu-burn-validation-job.yaml`, then `tofu destroy`.
- **Exit Criteria**: All 42 pytest cases in `01-gpu-cluster-blueprint/tests/` (40 CPU + 2 `@pytest.mark.gpu`), `tests/validate_manifests.sh`, `kubeconform` (43 resources across 17 files: 31 Valid, 12 Skipped), `tflint`, and `trivy config` pass; Grafana renders live simulated DCGM panels locally. Also complete the progressive labs in [01-gpu-cluster-blueprint/tutorials/](01-gpu-cluster-blueprint/tutorials/README.md) (`system/storage/gds_io_bench.py`, `k8s/hami-vgpu-config.yaml`, `k8s/slinky-slurm-cluster.yaml`, `k8s/telemetry/tetragon-gpu-tracing-policy.yaml`).

---

## Phase 2: High-Throughput Inference & Serving (Weeks 7–12)

Repository: `02-llm-serving-stack/` (`high-performance-llm-serving-stack`)

### Week 7: Transformer Inference Mechanics, KV-Cache Math & PagedAttention
- **Core Concepts**:
  - Prefill (`GEMM`, compute-bound, determines **TTFT**) vs Decode (`GEMV`, memory-bandwidth bound, determines **TPOT** / **ITL**).
  - Exact GQA KV-cache byte calculation ($2 \times L \times H_{\text{kv}} \times d_{\text{head}} \times S \times B \times \text{bytes}$).
  - PagedAttention non-contiguous 16-token physical blocks, Continuous Batching (iteration-level scheduling), and Chunked Prefill.
- **Hands-On Lab**:
  - Study `docs/prefill-decode-and-kv-cache.md` and `engines/vllm/deployment.yaml`.
  - Launch `engines/mock_engine/server.py` locally and inspect live `vllm:time_to_first_token_seconds`, `vllm:kv_cache_usage_perc`, and `vllm:prefix_cache_hits_total` metrics under varying prompt lengths.
- **Exit Criteria**: Compute KV-cache VRAM for `Llama-3.1-8B` vs `Llama-3.1-70B` at 16k context, batch size 32, in FP16 vs FP8.

### Week 8: Multi-Engine Landscape — vLLM V1, SGLang HiCache & Triton + TensorRT-LLM
- **Core Concepts**:
  - **vLLM V1 (`v0.15.0`)**: `VLLM_USE_V1=1`, `VLLM_USE_V2_MODEL_RUNNER=1`, PagedAttention, FlashInfer backend, `LeaderWorkerSet` multi-node `TP=8, PP=2` for 70B models (`engines/vllm/multi-node-tp-pp.yaml`).
  - **SGLang (`v0.5.9`)**: RadixAttention LRU prefix tree, `--enable-hierarchical-cache` (HiCache), `--kv-cache-dtype fp8_e4m3`, and Longest-Prefix-Match (`--schedule-policy lpm`) for multi-turn chat and shared system prompts.
  - **Triton (`25.12`) + TensorRT-LLM & `trtllm-serve`**: Ahead-of-time engine compilation (`engines/triton-trtllm/build-trtllm-engine.sh` with ModelOpt `fp8`/`nvfp4`), `inflight_fused_batching`, `config.pbtxt`, and PyTorch-native `trtllm-serve` for Blackwell NVFP4 (`engines/triton-trtllm/trtllm-serve-nvfp4.yaml`).
- **Hands-On Lab**:
  - Compare `engines/vllm/deployment.yaml`, `engines/sglang/deployment.yaml`, `engines/triton-trtllm/deployment.yaml`, `engines/triton-trtllm/trtllm-serve-nvfp4.yaml`, and `engines/triton-trtllm/model_repository/tensorrt_llm/config.pbtxt`.
  - Run `engines/sglang/radix-cache-benchmark.py` and `benchmarks/kv_cache_planner.py` (`llama-3.3-70b`, `qwen3-32b`, `gb200-192gb`) locally.
- **Exit Criteria**: Articulate when SGLang RadixAttention + HiCache outperforms vLLM and why Triton + TRT-LLM AOT engines require per-GPU-architecture compilation.

### Week 9: Quantization (FP8, NVFP4, AWQ) & Speculative Decoding (EAGLE-3)
- **Core Concepts**:
  - Weight-and-activation quantization (`FP8 E4M3 W8A8` on Ada/Hopper Compute >= 8.9), **Blackwell `NVFP4` (`FP4`)** microscaled 4-bit Tensor Core execution, and weight-only quantization (`AWQ` / `GPTQ INT4` with `Marlin W4A16` fused dequant kernels on Ampere).
  - Lossless Speculative Decoding (`Llama-3.1-8B` target + `Llama-3.2-1B` draft or **EAGLE-3** feature-fusion heads via `--speculative-config`, $K=5$): expected tokens per verification step $\frac{1-\alpha^{K+1}}{1-\alpha}$.
- **Hands-On Lab**:
  - Inspect `configs/quantization-matrix.yaml`, `configs/quantization-fp8.yaml`, `configs/kv-cache-tuning.yaml`, and `engines/vllm/speculative-deployment.yaml`.
  - Read `docs/quantization-and-speculative.md`.
- **Exit Criteria**: Explain why FP8 slows down on Ampere A100 compared to `awq_marlin`, why `NVFP4` unlocks Blackwell density, and why speculative decoding loses effectiveness at very high batch sizes.

### Week 10: Disaggregated Prefill/Decode (Dynamo, GAIE v1) & Constrained Decoding
- **Core Concepts**:
  - Why co-locating prefill and decode violates tail TPOT SLOs on mixed short/long workloads.
  - **vLLM V1 + NIXL**, **NVIDIA Dynamo** (`engines/vllm/dynamo-disaggregated.yaml` `DynamoGraphDeployment` with `NixlConnector` RDMA), and **`llm-d`** (`GAIE` `inference.networking.k8s.io/v1` `InferencePool` + Go Endpoint Picker `EPP` in `gateways/gaie-llm-d/inference-pool.yaml`, `gateways/gaie-llm-d/epp-deployment.yaml`, and `gateways/gaie-llm-d/epp-go/main.go`): transferring KV-cache pages asynchronously over RDMA/NVLink from prefill pools to decode pools with KV-prefix-aware Rendezvous routing.
  - Constrained JSON/schema decoding via FSM logit masking (`xgrammar` via `--structured-outputs-config` / `--grammar-backend xgrammar`) and SGLang jump-forward acceleration.
- **Hands-On Lab**:
  - Study `docs/disaggregated-prefill-decode.md`, `engines/vllm/disaggregated-pd-deployment.yaml`, and `benchmarks/structured_output_bench.py` (`--mode structured_outputs`).
  - Prototype a two-instance local simulation (low-TTFT instance vs low-TPOT instance) with `engines/mock_engine/server.py` environment variables (`MOCK_BASE_TTFT_MS`, `MOCK_BASE_TPOT_MS`).
- **Exit Criteria**: Diagram the full KV-cache handoff path between prefill and decode pools and identify the network bandwidth requirement per request.

### Week 11: LLM API Gateways (LiteLLM, Envoy AI Gateway) & Semantic Caching
- **Core Concepts**:
  - LiteLLM (`v1.68.0`) latency-based EWMA routing, RPM/TPM budgets, fallback chains, and Redis semantic caching.
  - Envoy AI Gateway Kubernetes Gateway API (`GatewayClass`, `AIGatewayRoute`, `AIServiceBackend`, `BackendTrafficPolicy` token rate limits, 80/20 weighted canary splits).
  - Two-tier caching (`gateways/semantic-cache/proxy.py`): exact SHA-256 hash lookup + normalized embedding cosine similarity (`>= 0.90`), SSE streaming passthrough, and schema-isolated cache keys.
- **Hands-On Lab**:
  - Run `engines/mock_engine/server.py` (`:8000`) and `gateways/semantic-cache/proxy.py` (`:4001`), send identical and paraphrased prompts, and inspect `X-Cache-Status` and `/metrics`.
  - Review `gateways/envoy-ai-gateway/` and `gateways/litellm/deployment.yaml`, and inspect the in-process Gateway-to-Engine ASGI verification in `tests/test_gateway_e2e.py`.
- **Exit Criteria**: Pass all semantic cache and gateway E2E tests (`tests/test_semantic_cache.py`, `tests/test_gateway_e2e.py`) and verify exact vs semantic hit headers live.

### Week 12: KEDA Queue/KV Autoscaling, Load Testing & Phase 2 Cloud Sprint
- **Core Concepts**:
  - Why CPU/RAM HPA fails for pre-allocated LLM engines (`--gpu-memory-utilization 0.90`).
  - KEDA scaling on `vllm:num_requests_waiting` / `vllm:kv_cache_usage_perc` (`scaling/keda-vllm-scaledobject.yaml`) and `sglang:num_queue_reqs` / `sglang:token_usage` (`scaling/keda-sglang-scaledobject.yaml`) with `0s` scale-up and `300s` scale-down stabilization windows.
  - Measuring p50/p90/p95/p99 TTFT, TPOT, ITL, E2E latency, and SLO Goodput (% meeting TTFT <= 250ms and TPOT <= 50ms), plus ServiceMonitor scraping (`scaling/servicemonitor.yaml`).
- **Hands-On Lab**:
  - Deploy serving stack in Kind (`just serving-up` or `USE_LOCAL_IMAGES=true just kind-e2e` using `engines/mock_engine/Dockerfile` and `gateways/semantic-cache/Dockerfile`), run `benchmarks/bench_runner.py`, `benchmarks/locustfile.py`, and `benchmarks/k6-load-test.js`, and compare JSON outputs with `benchmarks/compare_reports.py`.
  - *(Optional 20% Cloud Sprint)*: Run FP8 vs AWQ benchmark on a single `g5.12xlarge` or `L40S`/`H100` for 2-3 hours, capture real `compare_reports.py` table, then terminate.
- **Exit Criteria**: All 29 Python pytest cases and 4 Go EPP `-race` tests (`gateways/gaie-llm-d/epp-go/main_test.go`) in `02-llm-serving-stack` pass alongside `kubeconform` (54 resources across 22 files: 38 Valid, 16 Skipped) and `trivy config` (0 findings across 25 config targets). Also complete [02-llm-serving-stack/tutorials/](02-llm-serving-stack/tutorials/README.md) (`engines/sglang/epd-disaggregated.yaml`, `configs/lmcache-mooncake-tiering.yaml`, `benchmarks/kv_tier_simulator.py`, `gateways/mcp-gateway/mcp_router.py`, `gateways/mcp-gateway/mcp-gateway-route.yaml`).

---

## Phase 3: Distributed Training, Ray & Post-Training Pipelines (Weeks 13–18)

Repository: `03-distributed-finetuning/` (`distributed-finetuning-pipeline`)

### Week 13: PyTorch DDP vs FSDP2 (`DTensor`/`DeviceMesh`) & Mixed Precision
- **Core Concepts**:
  - Static training memory breakdown ($16\Psi$ bytes for mixed-precision AdamW: `bf16` weights + `bf16` grads + `fp32` master/momentum/variance) vs `fp8` / **OCP `mxfp8` (`E8M0` block-32 TorchAO specs)**.
  - ZeRO-1 (optimizer) vs ZeRO-2 (+gradients) vs ZeRO-3 / **PyTorch FSDP2 (`torch.distributed.fsdp.fully_shard`, `MixedPrecisionPolicy`, `CPUOffloadPolicy`)** per-parameter `DTensor` sharding over an N-D `DeviceMesh(dp_shard, cp, tp, ep, pp)`.
  - Activation checkpointing (trading ~33% extra compute for massive activation VRAM reduction) and **TorchTitan** N-D parallelism composition.
- **Hands-On Lab**:
  - Study `docs/fsdp-and-lora-mechanics.md`, `pipeline/config.py`, and `pipeline/ddp_fsdp_trainer.py`.
  - Trace `train_lora_adapter_local` forward/backward math on CPU and run `pipeline/memory_estimator.py --compare-all`.
- **Exit Criteria**: Calculate per-GPU static memory for a 7B and 70B model under DDP vs 8-GPU FSDP2 (`bf16` vs `fp8`/`mxfp8`).

### Week 14: LoRA, QLoRA, 4D Parallelism (TP/PP/DP/CP) & `torch.compile`
- **Core Concepts**:
  - Low-Rank Adaptation ($W_0 + \frac{\alpha}{r} B A$) shrinking trainable parameters by >99% (`8.03B -> ~35M`).
  - QLoRA 4-bit NormalFloat (`NF4`), double quantization, and paged AdamW optimizers.
  - 3D/4D Parallelism (`TP x PP x DP x CP`) with `FlexAttention`/Ring Context Parallelism (`cp_size`) for 64k–128k contexts + `torch.compile` / CUDA Graphs.
- **Hands-On Lab**:
  - Study `docs/post-training-and-3d-parallelism.md` and `pipeline/config.py`.
  - Experiment with `LoRAConfig` rank/alpha values in `pipeline/ddp_fsdp_trainer.py` and `cp`/`fp8`/`mxfp8` flags in `pipeline/memory_estimator.py`.
- **Exit Criteria**: Explain why `B` is initialized to zero in LoRA and why `TP` is bounded by NVLink while `PP`/`CP` scale across nodes.

### Week 15: Ray Core, Ray Train v2 & KubeRay Orchestration
- **Core Concepts**:
  - Ray (`rayproject/ray:2.43.0`) architecture: Head node (`GCS`, Dashboard, `num-cpus=0`), Worker groups, Placement Groups, Object Store (`/dev/shm` plasma memory mounted on both head and worker pods).
  - KubeRay CRDs: `RayCluster` (`ray/ray-cluster-gpu.yaml`), `RayJob` (`ray/ray-job-finetune.yaml`), and `RayService` (`ray/ray-serve-lora.yaml`).
  - **Ray Train v2** (`RAY_TRAIN_V2_ENABLED=1`, `RunConfig`) worker fault recovery and checkpoint coordination (`pipeline/ray_train_job.py`).
- **Hands-On Lab**:
  - Deploy KubeRay operator + local `RayCluster` (`ray/ray-cluster-local.yaml`) in Kind (`just ray-up`), inspect dashboard (`http://localhost:8265`), and review `pipeline/ray_train_job.py`.
- **Exit Criteria**: Explain the role of `/dev/shm` sizing (`16Gi` in `ray/ray-cluster-gpu.yaml`) for both NCCL shared-memory transport and Ray's plasma object store.

### Week 16: High-Throughput Data Curation, Sequence Packing, MinIO/S3 & Vector Databases
- **Core Concepts**:
  - S3-compatible object storage (`MinIO`) bucket separation (`datasets`, `checkpoints`, `model-registry`) and streaming shards with Alpaca/ShareGPT/OpenAI message normalization (`ingestion/stream_ingest.py`).
  - Exact SHA-256 deduplication vs MinHash-LSH fuzzy deduplication + n-gram eval decontamination (`ingestion/fuzzy_dedup.py`) and FlashAttention/FlexAttention sequence packing (`position_ids`/`document_ids`/`max_seqlen` in `ingestion/sequence_packer.py`).
  - Vector database indexing internals: Qdrant HNSW (`m=16, ef_construct=128`) vs PostgreSQL `pgvector` HNSW (`vector_cosine_ops` with `pg_isready` probe).
- **Hands-On Lab**:
  - Inspect `storage/minio-deployment.yaml`, `storage/qdrant-deployment.yaml`, and `storage/pgvector-deployment.yaml`.
  - Run `ingestion/sample_dataset.py`, `ingestion/stream_ingest.py`, and `ingestion/vector_indexer.py --dry-run`.
- **Exit Criteria**: Pass `tests/test_ingestion.py` and `tests/test_training_math_and_dedup.py` verifying deduplication, eval decontamination, sequence packing, and 384-dim vector batch generation.

### Week 17: Post-Training Orchestration (`VeRL` / `GRPO` / `RLVR`) & Evaluation Gates
- **Core Concepts**:
  - Heterogeneous Ray post-training loops (**VeRL** 3D-HybridEngine in `pipeline/grpo_rlvr.py`): vLLM V1 rollout actors + deterministic **RLVR** verifier actors (unit tests/math) + **FSDP2/TorchTitan** critic-free **GRPO** group-advantage & unbiased KL policy update actors + NCCL weight sync.
  - Automated quality & regression gating (`registry/model_eval_gate.py`): absolute ceilings (`eval_loss`, `perplexity`, `safety_pass_rate`, `p95_latency_ms`, optional `verifiable_reward_rate`) plus relative regression delta vs production baseline.
- **Hands-On Lab**:
  - Run `pipeline/orchestrator.py --workdir /tmp/ft-run --version v1.1.0 --fuzzy-dedup --precision bf16` and `pipeline/orchestrator.py --workdir /tmp/ft-grpo --version v1.2.0 --mode grpo --min-rlvr 0.5`, inspect serialized `lora_adapter.json`, SHA-256 manifest, and OMS provenance bundle.
  - Test blocking a candidate regression with `--max-loss 0.10` and inspect `tests/test_grpo_rlvr.py`.
- **Exit Criteria**: Explain why evaluation gates must compare against the *active production* baseline in addition to static thresholds, and why GRPO eliminates the critic value network.

### Week 18: OMS/Sigstore Model Signing, Atomic Registry Rollback & Phase 3 Cloud Sprint
- **Core Concepts**:
  - Registry state machine: `CANDIDATE -> PRODUCTION -> ARCHIVED` and `REJECTED` / `ROLLED_BACK`.
  - Atomic manifest swaps (`write .tmp -> os.fsync -> os.replace`) with immutable SHA-256 checksums, pickle suffix rejection, and detached **OpenSSF Model Signing (OMS / Sigstore v0.3)** DSSE provenance bundles (`registry/model_signing.py`, `registry/storage_backend.py`).
  - O(1) rollback and SHA-256 + OMS integrity verification in `RayService` (`pipeline/ray_serve_app.py`) without rebuilding container images.
- **Hands-On Lab**:
  - Run `tests/test_pipeline_e2e.py`, `tests/test_ray_serve.py`, `tests/test_gpu_fsdp2.py` (`@pytest.mark.gpu`), and `registry/promotion_rollback.py` CLI (`register`, `promote`, `rollback`, `status`).
  - *(Optional 20% Cloud Sprint)*: Run multi-GPU `RayJob` on 2x Spot GPUs with MinIO/S3 checkpointing for 2-3 hours.
- **Exit Criteria**: All 27 pytest cases in `03-distributed-finetuning/tests/` (25 CPU + 2 `@pytest.mark.gpu` FSDP2 tests), `kubeconform` (14 resources across 7 files: 10 Valid, 4 Skipped), and `trivy config` (0 findings across 22 targets) pass cleanly. Also complete [03-distributed-finetuning/tutorials/](03-distributed-finetuning/tutorials/README.md) (`pipeline/parallel_5d_planner.py`, `pipeline/async_rl_sync.py`, `pipeline/agentic_rlvr.py`).

---

## Phase 4: Production Reliability, FinOps, Security & Portfolio (Weeks 19–24)

Repository: `04-production-reliability-finops/` (`production-reliability-finops`)

### Week 19: Spot GPU Fault-Tolerance, Async Checkpointing & XID/SDC/NCCL RAS Triage
- **Core Concepts**:
  - Cloud Spot preemption notices (120-second grace period), Node Termination Handler `v1.25.7` IMDSv2 `hop-limit=1` `hostNetwork` rebalance/scheduled draining, K8s events & Prometheus (`spot/spot-termination-handler.yaml`).
  - `ImdsSpotMonitor` (IMDSv2 token + 120s notice), `young_daly_checkpoint_interval`, `extra_state`, and non-blocking background checkpoint serialization trapping `SIGTERM` with `fsync` atomic writes and SHA-256 verification (`spot/async_checkpoint_manager.py`).
  - Hardware fault triage (`spot/straggler_detector.py`): NVIDIA XID severity tiers (`31/43/48/63/64/74/79/94/95/119/120/140`), NaN Silent Data Corruption (SDC) checks, and **NCCL 2.24+ RAS** collective mismatch triage.
- **Hands-On Lab**:
  - Study `docs/chaos-sdc-and-supply-chain.md` and run `test_async_checkpoint_flush_and_resume` in `tests/test_phase4.py`.
- **Exit Criteria**: Trace the timeline from AWS Spot 2-minute interruption notice through `SIGTERM` emergency flush to Ray Train v2 worker resumption.

### Week 20: Multi-Region Failover & Capacity Resilience
- **Core Concepts**:
  - Active-passive vs latency-hedged multi-region Envoy routing with active `/health` checks (`failover/multi-region-envoy-failover.yaml`).
  - Outlier detection (`consecutive_5xx: 3`, `healthy_panic_threshold: 0.0`, `max_ejection_time: 120s`), circuit-breaker thresholds (`max_connections`, `max_pending_requests`), and exponential backoff ejection with `record_probe()` (`failover/health_probe_router.py`).
- **Hands-On Lab**:
  - Inspect `failover/health_probe_router.py` and verify primary ejection + secondary failover + automatic recovery via `test_multi_region_failover_circuit_breaker`.
- **Exit Criteria**: Design a multi-region failover strategy accounting for cold-start scaling capacity in the secondary region.

### Week 21: Next-Gen FinOps, Unit Economics & Cloud Procurement Modeling
- **Core Concepts**:
  - Exact Cost-Per-1M-Tokens equation factoring post-2025 AWS P4d/P5 pricing plus **H200 (`p5e`)**, **B200 (`p6-b200`)**, and **GB200 NVL72 (`p6e-gb200`) `NVFP4`** profiles, quantization multipliers (`FP8`, `AWQ`, `NVFP4`), and cluster duty-cycle utilization (`finops/cost-per-token-calculator.py`).
  - Prompt vs completion cost weighting (memory-bandwidth bound decode vs compute-bound prefill).
  - OpenCost `customPricing.costModel` Kubernetes pod-level GPU billing attribution & tenant labels (`finops/opencost-values.yaml`) and break-even curves vs commercial APIs.
- **Hands-On Lab**:
  - Run `just finops-matrix QUANT="fp8"` and `python3 04-production-reliability-finops/finops/cost-per-token-calculator.py --compare-all --include-next-gen --quant nvfp4`.
- **Exit Criteria**: Determine the minimum sustained duty-cycle utilization required for self-hosted `Llama-3.1-8B` FP8 on `g5.2xlarge` to beat managed API pricing and compare H100 FP8 vs GB200 NVFP4 economics.

### Week 22: OTel GenAI + MCP Spans, Guardrails & Sigstore Supply-Chain Security
- **Core Concepts**:
  - OTLP trace/metric pipelines (`observability/otel-collector-config.yaml` with `health_check`, `deployment.environment.name`, and message-scrubbing attributes processor; `observability/langfuse-instrumentation.py`) following official **OpenTelemetry GenAI Semantic Conventions**: `AgentTraceSpan` (`invoke_agent`), `McpToolSpan` (`execute_tool`, `mcp.method.name`, W3C `_meta` carrier), `cache_read` tokens, and opt-in `OTEL_INSTRUMENTATION_GENAI_CAPTURE_MESSAGE_CONTENT`.
  - Gateway guardrails & rate limiting (`security/ai-guardrails-middleware.py`, `security/token_rate_limiter.py` `reconcile_tokens()`): Unicode Tag smuggling (`U+E0000-U+E007F`) decoding, expanded invisible-char stripping, 2026 secret/MCP-injection rules, and in-flight PII/PEM-key redaction.
  - Model supply-chain security (`security/safetensors_validator.py` supporting `F4`/`F8_E8M0`/`C64` dtypes + **Sigstore keyless bundle `model-signing v1.0` / DSSE / Rekor tlog** verification) and zero-trust Kubernetes `NetworkPolicy` isolation with `kubernetes.io/metadata.name: telemetry` and IMDS-blocking egress rules (`security/k8s-network-policies.yaml`).
- **Hands-On Lab**:
  - Review `observability/langfuse-instrumentation.py`, exercise the integrated gateway pipeline (`security/gateway_pipeline.py`), and run `pytest -v tests/` inside `04-production-reliability-finops/` (including `tests/test_e2e_ops.py`).
- **Exit Criteria**: All 28 pytest cases in `04-production-reliability-finops/tests/`, `kubeconform` (10 resources across 3 files: 7 Valid, 3 Skipped), and `trivy config` (0 unresolved findings, with `spot/spot-termination-handler.yaml` `KSV-0009` scoped to IMDSv2 `hop_limit=1`) pass; explain why `pickle`-based `.pt`/`.bin` weights are unsafe and how `NetworkPolicy` blocks IMDS/lateral movement. Also complete [04-production-reliability-finops/tutorials/](04-production-reliability-finops/tutorials/README.md) (`security/k8s-agent-sandbox.yaml`, `spot/durable_agent_runner.py`, `observability/otel_genai_evaluator.py`, `finops/goodput_idle_auditor.py`).

### Week 23: System Design Mock Interviews & Deep Dives
- **Core Concepts**:
  - Timed 45-minute whiteboard architecture drills across all five core domains in `04-production-reliability-finops/interview-prep/`:
    1. [Multi-Tenant GPU Cluster Architecture](04-production-reliability-finops/interview-prep/01-gpu-cluster-architecture.md)
    2. [LLM Serving Latency & Throughput Optimization](04-production-reliability-finops/interview-prep/02-llm-serving-latency-tradeoffs.md)
    3. [Distributed Training with FSDP & Ray](04-production-reliability-finops/interview-prep/03-distributed-training-fsdp-ray.md)
    4. [Spot Fault-Tolerance, Multi-Region & FinOps](04-production-reliability-finops/interview-prep/04-fault-tolerance-finops-design.md)
    5. [AI Security, Observability & Guardrails](04-production-reliability-finops/interview-prep/05-ai-security-observability-guardrails.md)
- **Hands-On Lab**:
  - Practice sketching each system diagram from blank paper with concrete numbers (HBM bandwidth, NVLink/MNNVL throughput, KV-cache GB, FSDP2/MXFP8 shard math, $/1M token unit costs).
- **Exit Criteria**: Defend every design tradeoff (MIG vs Time-Slicing vs DRA, FP8 vs NVFP4 vs AWQ, FSDP2 vs TP/PP/CP, KEDA queue/KV metrics vs CPU HPA) without notes.

### Week 24: Portfolio Launch, Benchmark Reports & Technical Writing
- **Core Concepts**:
  - Packaging reproducible open-source proof of work: clean READMEs, measured p50/p95/p99 benchmark tables, Mermaid architecture diagrams, and post-mortem/tradeoff write-ups.
- **Hands-On Lab**:
  - Execute `just test-all && just smoke-local && just kube-validate && just security-scan` from `ai-infra` root to verify all 4 submodules green (130 total tests: 4 Go EPP `-race` tests plus 126 Python pytest cases — 42 + 29 + 27 + 28, with 122 passing on CPU and 4 `@pytest.mark.gpu` tests gated via `just test-gpu`; 121 `kubeconform` resources across 49 files; 56 `trivy config` targets and `tflint` clean), complete the end-to-end capstone ([tutorials/05-end-to-end-capstone-project.md](tutorials/05-end-to-end-capstone-project.md)), and optionally run `just kind-build-images && USE_LOCAL_IMAGES=true just kind-e2e` (`shared/scripts/kind-e2e-smoke.sh`) when Docker is running.
  - Run `benchmarks/compare_reports.py` on captured serving runs and publish architecture notes alongside [system-architecture-diagrams.md](docs/portfolio/system-architecture-diagrams.md).
- **Exit Criteria**: All four repositories pass CI on `main`, include verified local/cloud benchmark evidence, and are ready for technical review and outreach.
