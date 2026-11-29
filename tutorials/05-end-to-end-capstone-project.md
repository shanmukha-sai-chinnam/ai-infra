# Tutorial 05: End-to-End Capstone — From Bare Metal GPUs to Governed Production Agents

This capstone stitches all four repositories together into a single production lifecycle following the system flow **Phase 1 (Cluster & Storage) -> Phase 3 (Fine-Tuning & Signing) -> Phase 2 (Serving & MCP Gateways) -> Phase 4 (Sandboxing, Replay, OTel CI Gates & FinOps)**.

```mermaid
flowchart TB
    subgraph S1["Stage 1: Phase 1 (Cluster, Scheduling & Storage)"]
        EKS["OpenTofu EKS 1.35 + DRA GA & ComputeDomain"] --> TAS["Kueue v1beta2 TAS & Slinky Slurm-on-K8s"]
        TAS --> STO["3FS / GPUDirect Storage + Tetragon eBPF"]
    end

    subgraph S2["Stage 2: Phase 3 (5D Fine-Tuning, RLVR & OMS Signing)"]
        DATA["MinHash Dedup + FlexAttention Packing"] --> FIVE["TorchTitan 5D + FSDP2 + Async RL Sync"]
        FIVE --> RLVR["GRPO + Multi-Turn Agentic RLVR"]
        RLVR --> SIGN["Eval Gate + OMS Sigstore Provenance"]
    end

    subgraph S3["Stage 3: Phase 2 (EPD Serving, LMCache & MCP Gateway)"]
        ENG["Multimodal EPD + Triton NVFP4 / SGLang"] --> KV["LMCache L1/L2/L3 + Mooncake NIXL"]
        KV --> EPP["GAIE v1 InferencePool + Go EPP + Semantic Cache"]
        EPP --> MCP["RFC 8707 MCP Gateway Router"]
    end

    subgraph S4["Stage 4: Phase 4 (Sandbox, Replay, Eval Gate & FinOps)"]
        SBX["K8s agent-sandbox (gVisor + IMDS NetworkPolicy)"] --> DUR["Temporal-Style Durable Workflow Replay"]
        DUR --> OTEL["OTel GenAI gen_ai.evaluation.result CI Gate"]
        OTEL --> FIN["Spot Failover + Goodput / Idle-GPU Audit"]
    end

    S1 -->|"Scheduled Multi-Node GPUs + Fast Checkpoints"| S2
    SIGN -->|"Signed SafeTensors Weights"| ENG
    MCP -->|"Scoped Tool Calls"| SBX
    STO -.->|"DCGM + Tetragon Telemetry"| FIN
```

---

## Scenario & Production Objectives

You are launching an internal coding and infrastructure assistant backed by a fine-tuned model (`Llama-3.3-70B` / `DeepSeek-V3` class) that executes repository tools inside isolated sandboxes, serves multi-turn RAG + agentic traffic under strict TTFT/TPOT SLOs, and enforces automated safety, evaluation, and FinOps gates before promotion.

---

## Stage 1 (Phase 1): Cluster Provisioning, DRA/TAS Scheduling & 3FS + GDS Storage

1. **Cluster & Topology Foundation**:
   - Cloud VPC/EKS topology in [terraform/main.tf](../01-gpu-cluster-blueprint/terraform/main.tf) pairs private EKS 1.35 GPU pools (`ON_DEMAND` + `SPOT`, IMDSv2 enforced, S3/ECR VPC endpoints) with [99-ai-gpu-node.conf](../01-gpu-cluster-blueprint/system/sysctl/99-ai-gpu-node.conf) and CDI ([configure-containerd.sh](../01-gpu-cluster-blueprint/system/nvidia-ctk/configure-containerd.sh)).
2. **GPU Sharing & Gang Scheduling**:
   - Use [dra-gpu-resourceclaim.yaml](../01-gpu-cluster-blueprint/k8s/dra-gpu-resourceclaim.yaml) (`resource.k8s.io/v1` + `ComputeDomain`) for NVLink-island allocations, [kueue-gang-scheduling.yaml](../01-gpu-cluster-blueprint/k8s/kueue-gang-scheduling.yaml) (`v1beta2` TAS) to prevent partial multi-node deadlocks, [hami-vgpu-config.yaml](../01-gpu-cluster-blueprint/k8s/hami-vgpu-config.yaml) for fractional dev slices, and [slinky-slurm-cluster.yaml](../01-gpu-cluster-blueprint/k8s/slinky-slurm-cluster.yaml) for Slurm-on-Kubernetes convergence.
3. **Storage & Runtime Security Diagnostics**:
   - Benchmark GPUDirect Storage (`cuFile` P2P DMA vs UVM/unaligned CPU bounce) and DeepSeek 3FS CRAQ/USRBIO checkpoint throughput, and attach eBPF runtime tracing for `.safetensors` reads and GPU ioctls via [tetragon-gpu-tracing-policy.yaml](../01-gpu-cluster-blueprint/k8s/telemetry/tetragon-gpu-tracing-policy.yaml):

```bash
python3 01-gpu-cluster-blueprint/system/storage/gds_io_bench.py --json
```

Deep dive: [Phase 1 Storage, Slinky & eBPF Lab](../01-gpu-cluster-blueprint/tutorials/03-storage-slinky-ebpf-failure-labs.md).

---

## Stage 2 (Phase 3): 5D/FSDP2 + GRPO/Agentic RLVR Fine-Tuning & OMS Signing

1. **Data Curation & Sequence Packing**:
   - Normalize corpora, strip near-duplicates and eval leaks with [fuzzy_dedup.py](../03-distributed-finetuning/ingestion/fuzzy_dedup.py), and pack sequences without cross-document attention leakage using [sequence_packer.py](../03-distributed-finetuning/ingestion/sequence_packer.py).
2. **5D Parallelism, FSDP2 & Async RL Weight Sync**:
   - Plan the 5D `DeviceMesh` (`DP x FSDP2 x TP x CP x EP`) with DeepEP FP8 All-to-All and Ring/Ulysses Context Parallelism (`128k+`), then validate bounded-staleness Mooncake TE weight synchronization and Zephon elastic shard resumption:

```bash
python3 03-distributed-finetuning/pipeline/parallel_5d_planner.py --json
python3 03-distributed-finetuning/pipeline/async_rl_sync.py --json
```

3. **GRPO + Agentic RLVR & OMS Signing**:
   - Execute the local end-to-end orchestration pipeline in GRPO/RLVR mode ([grpo_rlvr.py](../03-distributed-finetuning/pipeline/grpo_rlvr.py) and [agentic_rlvr.py](../03-distributed-finetuning/pipeline/agentic_rlvr.py)), enforce baseline regression ceilings in [model_eval_gate.py](../03-distributed-finetuning/registry/model_eval_gate.py), and emit a detached OpenSSF Model Signing (OMS / Sigstore) bundle via [model_signing.py](../03-distributed-finetuning/registry/model_signing.py):

```bash
tmpdir=$(mktemp -d) && trap 'rm -rf "$tmpdir"' EXIT && \
  uv run --no-project --with pydantic --with boto3 --with httpx --with pyyaml \
  python3 03-distributed-finetuning/pipeline/orchestrator.py --workdir "$tmpdir" --version v1.2.0 --mode grpo --min-rlvr 0.5
```

Deep dive: [Phase 3 TorchTitan 5D, DeepEP & Async RLVR Tutorial](../03-distributed-finetuning/tutorials/02-torchtitan-5d-deepep-async-rl.md).

---

## Stage 3 (Phase 2): Disaggregated EPD Serving, GAIE Go EPP, LMCache & MCP Gateway

1. **Disaggregated EPD & Hierarchical KV Tiering**:
   - Separate encode, prefill, and decode pools ([epd-disaggregated.yaml](../02-llm-serving-stack/engines/sglang/epd-disaggregated.yaml) and [dynamo-disaggregated.yaml](../02-llm-serving-stack/engines/vllm/dynamo-disaggregated.yaml)) and back multi-turn prefix reuse with `L1 HBM -> L2 DRAM -> L3 NVMe/3FS` tiering ([lmcache-mooncake-tiering.yaml](../02-llm-serving-stack/configs/lmcache-mooncake-tiering.yaml)):

```bash
python3 02-llm-serving-stack/benchmarks/kv_tier_simulator.py --json
```

2. **GAIE `v1` Go EPP, Semantic Cache & RFC 8707 MCP Gateway**:
   - Route requests through Envoy AI Gateway ([gateway.yaml](../02-llm-serving-stack/gateways/envoy-ai-gateway/gateway.yaml)), KV-prefix-aware GAIE `InferencePool` + Go Endpoint Picker ([inference-pool.yaml](../02-llm-serving-stack/gateways/gaie-llm-d/inference-pool.yaml) and [main.go](../02-llm-serving-stack/gateways/gaie-llm-d/epp-go/main.go)), two-tier semantic cache ([proxy.py](../02-llm-serving-stack/gateways/semantic-cache/proxy.py)), and RFC 8707 audience-bound MCP tool routing ([mcp_router.py](../02-llm-serving-stack/gateways/mcp-gateway/mcp_router.py) and [mcp-gateway-route.yaml](../02-llm-serving-stack/gateways/mcp-gateway/mcp-gateway-route.yaml)).

Deep dive: [Phase 2 Disaggregated EPD, LMCache & MCP Gateways Tutorial](../02-llm-serving-stack/tutorials/02-disaggregated-epd-lmcache-gateways.md).

---

## Stage 4 (Phase 4): `gVisor` Agent Sandboxes, Durable Replay, OTel Eval Gate & FinOps Audit

1. **Hardened `agent-sandbox` (`gVisor`) & Zero-Trust Egress**:
   - Isolate untrusted MCP code execution inside [k8s-agent-sandbox.yaml](../04-production-reliability-finops/security/k8s-agent-sandbox.yaml) (`agents.x-k8s.io/v1alpha1` `SandboxTemplate`/`SandboxWarmPool`/`SandboxClaim`, `runtimeClassName: gvisor`, restricted `PodSecurity`, and `NetworkPolicy` blocking EC2 IMDS `169.254.169.254/32` and internal CIDRs).
2. **Temporal-Style Durable Replay Across Preemptions**:
   - Survive mid-workflow Spot preemptions without duplicating side-effecting MCP deployments via event-sourced `WorkflowHistory` and deterministic idempotency keys:

```bash
python3 04-production-reliability-finops/spot/durable_agent_runner.py --demo
```

3. **OTel GenAI `gen_ai.evaluation.result` CI Gate**:
   - Emit `gen_ai.client.inference` spans and block model rollouts when quantized/speculative candidates regress faithfulness, quality, TTFT, or cost:

```bash
python3 04-production-reliability-finops/observability/otel_genai_evaluator.py --demo
```

4. **Spot Failover, Multi-Region Routing & FinOps Cached-Token / Idle-GPU Audit**:
   - Combine IMDSv2 emergency checkpointing ([async_checkpoint_manager.py](../04-production-reliability-finops/spot/async_checkpoint_manager.py)), multi-region Envoy circuit breakers ([health_probe_router.py](../04-production-reliability-finops/failover/health_probe_router.py)), and fleet Goodput/MFU, `cache_read.input_tokens` savings, and MIG/HAMi right-sizing audits:

```bash
python3 04-production-reliability-finops/finops/goodput_idle_auditor.py --demo
python3 04-production-reliability-finops/finops/cost-per-token-calculator.py --compare-all --include-next-gen --quant nvfp4
```

Deep dive: [Phase 4 Agent Sandbox, OTel Eval Gates & FinOps Auditing Tutorial](../04-production-reliability-finops/tutorials/02-agent-sandbox-otel-evals-finops.md).

---

## Full Workspace Validation Gate

Confirm the entire integrated stack passes formatting, link/Mermaid checks, Go `-race` tests, all Python suites, Kubernetes schema validation, and Trivy/TFLint security scans:

```bash
nix develop --command bash -c 'just check && just tofu-fmt && just test-all && just smoke-local && just kube-validate && just security-scan'
```
