# 04: Production Reliability, FinOps & AI Security

Maps to: [04-production-reliability-finops](../../04-production-reliability-finops/README.md)

---

## 1. Spot GPU Preemption, `ImdsSpotMonitor` & Async Checkpointing

- **Beginner (Renting a Standby Airline Seat with a Parachute)**: Spot GPUs cost 65–75% less than on-demand nodes, but the cloud landlord can evict you with a **120-second eviction notice**. If training state only lives in VRAM, eviction erases hours of work.
- **Intermediate (`SIGTERM` Trap, `ImdsSpotMonitor` & `fsync`)**: [spot-termination-handler.yaml](../../04-production-reliability-finops/spot/spot-termination-handler.yaml) runs NTH `v1.25.7` with IMDSv2 `hop-limit=1` `hostNetwork` rebalance/scheduled draining. [async_checkpoint_manager.py](../../04-production-reliability-finops/spot/async_checkpoint_manager.py) pairs `ImdsSpotMonitor` (IMDSv2 token + 120s notice) and `young_daly_checkpoint_interval` with `SIGTERM` emergency flushes, `fsync` atomic `.tmp -> replace` writes, and SHA-256 verification so Ray Train v2 resumes with zero step loss.
- **Advanced (Async Distributed Checkpointing)**: Copying 140 GiB from GPU HBM synchronously freezes training for minutes. Staging tensors from GPU -> pinned host RAM -> background S3 upload overlaps I/O with the next training steps.

---

## 2. Silent Data Corruption (SDC), XID Severity Tiers & NCCL 2.24+ RAS

- **Beginner (Flat Tire vs Bent Wheel Alignment)**: A blown tire (**Hard Fault / XID 79**: GPU fell off PCIe bus) stops the car immediately—easy to spot. Bent alignment (**Silent Data Corruption / Straggler**) keeps rolling while quietly corrupting gradients into `NaN` or forcing 63 healthy GPUs to wait at every `AllReduce` barrier for 1 sick GPU running at 30% clock speed.
- **Intermediate & Advanced**: [straggler_detector.py](../../04-production-reliability-finops/spot/straggler_detector.py) classifies XID severity tiers (`31/43/48/63/64/74/79/94/95/119/120/140`), detects `NaN` SDC tensors, triages **NCCL 2.24+ RAS** collective mismatches, and quarantines nodes failing `nccl-tests` bandwidth medians by >15% ([chaos-sdc-and-supply-chain.md](../../04-production-reliability-finops/docs/chaos-sdc-and-supply-chain.md)).

---

## 3. Multi-Region Failover & Exponential Backoff Circuit Breakers

- **Beginner (Electrical Circuit Breaker + Backup Generator)**: If the primary power grid in `us-east-1` starts sparking (`3 consecutive 5xx` errors or p95 latency spikes >1500ms), waiting for timeouts backs up every user request into a pileup. A **Circuit Breaker** trips open instantly with active `/health` probes, `healthy_panic_threshold: 0.0`, `max_ejection_time: 120s`, and exponential backoff ejection ([multi-region-envoy-failover.yaml](../../04-production-reliability-finops/failover/multi-region-envoy-failover.yaml), [health_probe_router.py](../../04-production-reliability-finops/failover/health_probe_router.py)).
- **Advanced (Capacity Warming)**: Secondary regions cannot handle 100% surge traffic instantly if scaled to zero; keep warm baseline replicas or pre-cached weights on fast regional NVMe/EBS volumes.

---

## 4. Next-Gen FinOps & Cost-Per-1M-Tokens Unit Economics

- **Beginner (Airline Seat-Mile Cost)**: Buying a \$98/hr `p5.48xlarge` (8x H100) looks terrifying until you realize it pumps out 6,840 tokens/sec in FP8—and next-gen **H200 (`p5e`)**, **B200 (`p6-b200`)**, and **GB200 NVL72 (`p6e-gb200`) `NVFP4`** clusters push token density far higher. Meanwhile, an underutilized \$1.21/hr GPU sitting idle at 5% utilization costs more per token than commercial APIs.
- **Intermediate & Advanced**: [cost-per-token-calculator.py](../../04-production-reliability-finops/finops/cost-per-token-calculator.py) models post-2025 AWS P4d/P5 pricing alongside next-gen `NVFP4` profiles (`--include-next-gen --quant nvfp4`) and splits blended cost into `0.35x` prompt cost vs `1.65x` decode cost, paired with OpenCost `customPricing.costModel` ([opencost-values.yaml](../../04-production-reliability-finops/finops/opencost-values.yaml)) for per-tenant GPU chargebacks.

---

## 5. OTel GenAI + MCP Spans, Guardrails & Sigstore Supply-Chain Security

- **Beginner (Flight Black Box + Airport X-Ray + Tamper-Evident Seals)**:
  - **OTel GenAI (`gen_ai.*`) + MCP Spans + Langfuse** ([otel-collector-config.yaml](../../04-production-reliability-finops/observability/otel-collector-config.yaml), [langfuse-instrumentation.py](../../04-production-reliability-finops/observability/langfuse-instrumentation.py)): Flight recorder emitting `AgentTraceSpan` (`invoke_agent`), `McpToolSpan` (`execute_tool`, `mcp.method.name`, W3C `_meta` carrier), `cache_read` tokens, `ttft_ms`, `tpot_ms`, and opt-in `OTEL_INSTRUMENTATION_GENAI_CAPTURE_MESSAGE_CONTENT` with collector-side message scrubbing.
  - **Prompt & MCP Guardrails** ([gateway_pipeline.py](../../04-production-reliability-finops/security/gateway_pipeline.py), [ai-guardrails-middleware.py](../../04-production-reliability-finops/security/ai-guardrails-middleware.py), [token_rate_limiter.py](../../04-production-reliability-finops/security/token_rate_limiter.py)): Airport X-ray decoding **Unicode Tag smuggling (`U+E0000-U+E007F`)**, stripping invisible chars, blocking 2026 secret/MCP-injection patterns, redacting PII/PEM keys, and reconciling token budgets via `reconcile_tokens()`.
  - **`safetensors` (`F4`/`F8_E8M0`), Sigstore & `NetworkPolicy`** ([safetensors_validator.py](../../04-production-reliability-finops/security/safetensors_validator.py), [k8s-network-policies.yaml](../../04-production-reliability-finops/security/k8s-network-policies.yaml)): Rejecting `pickle` RCE (`.bin`/`.pt`), validating `safetensors` including `F4`/`F8_E8M0`/`C64` dtypes, verifying keyless **Sigstore (`model-signing v1.0` / DSSE / Rekor tlog)** provenance bundles, and enforcing Kubernetes `NetworkPolicy` isolation with IMDS-blocking egress rules.
