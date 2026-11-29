# End-to-End AI Infrastructure System Diagrams

See the [Master Tutorials Index](../../tutorials/README.md) and [End-to-End Capstone Project](../../tutorials/05-end-to-end-capstone-project.md) for runnable labs exercising every block below.

## Unified Four-Phase Topology

```mermaid
flowchart TB
    subgraph Phase1["1. GPU Cluster Blueprint (production-gpu-cluster-blueprint)"]
        TOFU["OpenTofu 1.11 VPC & EKS 1.35 Pools"] --> K8S["K8s 1.35 + GPU Operator CDI & NPD"]
        K8S --> PART["MIG, Time-Slicing, HAMi vGPU, DRA GA / ComputeDomain & Kueue v1beta2 TAS"]
        PART --> STO["Slinky Slurm-on-K8s, GPUDirect Storage / 3FS & Tetragon eBPF"]
        K8S --> MON["DCGM Exporter\nPrometheus & Grafana"]
    end

    subgraph Phase3["3. Distributed Fine-Tuning (distributed-finetuning-pipeline)"]
        ING["Stream Ingestion, MinHash Dedup & Packing\nMinIO S3 & Qdrant / pgvector"] --> RAY["KubeRay 2.43, Ray Train v2 & Zephon"]
        RAY --> FSDP["PyTorch FSDP2 + TorchTitan 5D / DeepEP & Async RL Agentic RLVR"]
        FSDP --> REG["Eval Gate + OMS Sigstore\nAtomic Promote / Rollback"]
    end

    subgraph Phase2["2. LLM Serving Stack (high-performance-llm-serving-stack)"]
        GW["Envoy AI Gateway + GAIE v1 Go EPP\nSemantic Cache & RFC 8707 MCP Gateway"] --> ENG["vLLM V1 + SGLang EPD / TRT-LLM NVFP4\nLMCache L1/L2/L3 + Mooncake NIXL"]
        ENG --> KEDA["KEDA Queue & KV-Cache Autoscaler"]
        LOAD["Locust / k6 / bench_runner.py / kv_tier_simulator.py"] --> GW
    end

    subgraph Phase4["4. Reliability, FinOps & Security (production-reliability-finops)"]
        SPOT["ImdsSpotMonitor, Async Checkpointer, Durable Replay & XID/NCCL RAS"] -.-> FSDP
        FAIL["Multi-Region Failover, Unicode/MCP Guardrails & gVisor agent-sandbox"] --> GW
        OTEL["OTel GenAI Eval Gate + MCP Spans\nLangfuse, Sigstore & Goodput/Idle FinOps"] --> ENG
    end

    REG -->|"OMS-Signed Weights"| ENG
    MON -->|"GPU Health & NVLink/KV Metrics"| KEDA
```
