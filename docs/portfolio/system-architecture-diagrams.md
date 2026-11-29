# End-to-End AI Infrastructure System Diagrams

## Unified Four-Phase Topology

```mermaid
flowchart TB
    subgraph Phase1["1. GPU Cluster Blueprint (production-gpu-cluster-blueprint)"]
        TOFU["OpenTofu 1.11 VPC & EKS 1.35 Pools"] --> K8S["K8s 1.35 + GPU Operator CDI & NPD"]
        K8S --> PART["MIG, Time-Slicing, DRA GA / ComputeDomain & Kueue v1beta2 TAS"]
        K8S --> MON["DCGM Exporter\nPrometheus & Grafana"]
    end

    subgraph Phase3["3. Distributed Fine-Tuning (distributed-finetuning-pipeline)"]
        ING["Stream Ingestion & Packing\nMinIO S3 & Qdrant / pgvector"] --> RAY["KubeRay 2.43 & Ray Train v2"]
        RAY --> FSDP["PyTorch FSDP2 + TorchTitan / VeRL GRPO+RLVR"]
        FSDP --> REG["Eval Gate + OMS Sigstore\nAtomic Promote / Rollback"]
    end

    subgraph Phase2["2. LLM Serving Stack (high-performance-llm-serving-stack)"]
        GW["LiteLLM / Envoy AI Gateway + GAIE v1 EPP\nSemantic & Exact Cache"] --> ENG["vLLM V1 + Dynamo / SGLang HiCache / TRT-LLM NVFP4"]
        ENG --> KEDA["KEDA Queue & KV-Cache Autoscaler"]
        LOAD["Locust / k6 / bench_runner.py"] --> GW
    end

    subgraph Phase4["4. Reliability, FinOps & Security (production-reliability-finops)"]
        SPOT["ImdsSpotMonitor, Async Checkpointer & XID/NCCL RAS"] -.-> FSDP
        FAIL["Multi-Region Failover & Unicode/MCP Guardrails"] --> GW
        OTEL["OTel GenAI + MCP Spans\nLangfuse, Sigstore & Next-Gen FinOps"] --> ENG
    end

    REG -->|"OMS-Signed Weights"| ENG
    MON -->|"GPU Health & NVLink/KV Metrics"| KEDA
```
