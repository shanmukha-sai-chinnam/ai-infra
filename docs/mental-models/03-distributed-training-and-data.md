# 03: Distributed Training, Ray & Data Pipelines

Maps to: [03-distributed-finetuning](../../03-distributed-finetuning/README.md)

---

## 1. PyTorch DDP vs FSDP (ZeRO-3) & Activation Checkpointing

- **Beginner (8 Copies of an Encyclopedia vs Splitting Chapters Across 8 Desks)**:
  - **Standard DDP**: Every single worker desk holds the entire 128 GiB set of weights, gradients, and AdamW optimizer binders. An 8B model won't even fit on a single 80 GiB GPU during full training (`16 bytes/param` = `~128 GiB`).
  - **FSDP (`FULL_SHARD` / ZeRO-3)**: Desk 1 holds Chapter 1, Desk 2 holds Chapter 2. When the team computes Layer 1, everyone briefly photocopies Chapter 1 (`AllGather`), finishes Layer 1, shreds the temporary copy, and repeats. Gradients are summed and split back to owners via `ReduceScatter`.
- **Intermediate (Activation Checkpointing)**: Storing intermediate layer activations for backpropagation can exceed weight memory at long context lengths. **Activation Checkpointing** throws away intermediate activations during forward pass and recomputes them on-the-fly during backward—trading ~33% extra compute for massive VRAM headroom.
- **Advanced (`use_orig_params=True`)**: Required in [ddp_fsdp_trainer.py](../../03-distributed-finetuning/pipeline/ddp_fsdp_trainer.py) when wrapping PEFT/LoRA models in FSDP so PyTorch preserves distinct `requires_grad` flags between frozen base shards and trainable adapters.

---

## 2. LoRA & QLoRA

- **Beginner (Sticky-Note Corrections vs Reprinting the Entire Textbook)**: Instead of reprinting a 10,000-page encyclopedia (`8B` parameters) to teach a model medical terminology, keep the original book locked under glass ($W_0$) and write tiny delta corrections on translucent sticky notes ($B \cdot A$) clipped over key pages.
- **Intermediate (Rank Decomposition)**: With rank $r=16$ (`LoRAConfig`), trainable weights shrink from `8.03B` to `~35M` (`0.43%`), collapsing optimizer memory from `96 GiB` to `<0.5 GiB`. Initializing $B = 0$ ensures $\Delta W = 0$ at step 0 so training begins smoothly from the intact pretrained model.
- **Advanced (QLoRA)**: Compresses the frozen $W_0$ matrix into 4-bit NormalFloat (`NF4`) with double quantization of scaling constants and paged AdamW states, fitting 70B fine-tuning onto single-node hardware.

---

## 3. 3D Parallelism (`TP` x `PP` x `DP` + `CP`) & `torch.compile`

- **Beginner (Multi-Factory Relay Team)**:
  - **Tensor Parallelism (`TP`)**: Two workers simultaneously lift opposite ends of the same heavy beam (`column/row split`). Requires screaming-fast intra-node NVLink ($TP \le 8$).
  - **Pipeline Parallelism (`PP`)**: Station 1 paints the chassis (Layers 1–20), passes it down the belt to Station 2 for the engine (Layers 21–40). Tolerates slower inter-node cables, at the cost of startup/teardown **pipeline bubbles**.
  - **Context Parallelism (`CP`)**: Splitting a 128k-token book page-by-page across GPUs via Ring Attention.
- **Intermediate & Advanced (`FSDP2` `DTensor`, `MXFP8`, `TorchTitan` & `torch.compile`)**:
  - **FSDP2 (`torch.distributed.fsdp.fully_shard` + `MixedPrecisionPolicy` + `CPUOffloadPolicy` + `DTensor` + N-D `DeviceMesh`)**: Replaces legacy FSDP1 `FlatParameter` wrappers with clean per-parameter `DTensor` sharding over `DeviceMesh(dp_shard, cp, tp, ep, pp)`, pairing natively with **TorchTitan**, `FlexAttention`/Ring CP, and **OCP `mxfp8` (`E8M0` block-32 TorchAO specs)** ([ddp_fsdp_trainer.py](../../03-distributed-finetuning/pipeline/ddp_fsdp_trainer.py), [memory_estimator.py](../../03-distributed-finetuning/pipeline/memory_estimator.py)).
  - **`torch.compile` + CUDA Graphs**: Python dispatches GPU kernels one line at a time (~15 us overhead per op). `torch.compile` fuses elementwise ops via TorchInductor/Triton, and **CUDA Graphs** record the whole step into a static GPU replay DAG with one single CPU launch.

---

## 4. Ray Train v2, KubeRay & `/dev/shm`

- **Beginner (General Contractor vs Individual Subcontractors)**: Writing raw `mpirun` socket code across 32 crashing cloud machines is brittle. **Ray (`rayproject/ray:2.43.0`)** acts as the general contractor: a Head node (`GCS` blueprint table) tracks tasks and automatically reschedules work onto healthy worker pods managed by Kubernetes (**KubeRay**) with **Ray Train v2** (`RAY_TRAIN_V2_ENABLED=1`, `RunConfig` in [ray_train_job.py](../../03-distributed-finetuning/pipeline/ray_train_job.py)).
- **Intermediate (Why `/dev/shm` Matters)**: Both Ray's Plasma zero-copy object store and NCCL intra-node shared-memory transport write directly to `/dev/shm`. Docker/Kubernetes defaults `/dev/shm` to `64 MiB`, causing immediate bus errors (`SIGBUS`) unless mounted on both head and worker pods as a `memory` `emptyDir` (`sizeLimit: 16Gi` in [ray-cluster-gpu.yaml](../../03-distributed-finetuning/ray/ray-cluster-gpu.yaml)).
- **Advanced (`VeRL` 3D-HybridEngine, `GRPO` & `RLVR` Actor Topologies)**: Reasoning post-training runs **VeRL** ([grpo_rlvr.py](../../03-distributed-finetuning/pipeline/grpo_rlvr.py)) on Ray with vLLM V1 rollout actors, deterministic **RLVR** verifiers (unit tests/math checkers), and **FSDP2/TorchTitan** policy trainers executing critic-free **GRPO** group-advantage + unbiased KL updates ([post-training-and-3d-parallelism.md](../../03-distributed-finetuning/docs/post-training-and-3d-parallelism.md)).

---

## 5. Data Packing, Vector Indexes (HNSW), OMS Signing & Rollback

- **Beginner (Sorted Pantry + Library Index + Safety Inspector)**:
  - **SHA-256 / MinHash-LSH Dedup, Eval Decontamination & Sequence Packing** ([stream_ingest.py](../../03-distributed-finetuning/ingestion/stream_ingest.py), [fuzzy_dedup.py](../../03-distributed-finetuning/ingestion/fuzzy_dedup.py), [sequence_packer.py](../../03-distributed-finetuning/ingestion/sequence_packer.py)): Normalizes Alpaca/ShareGPT/OpenAI messages, removes duplicate and benchmark-leaked rows, packs `position_ids`/`document_ids`/`max_seqlen` for FlashAttention/FlexAttention, and writes shards to MinIO S3 buckets.
  - **HNSW Vector Index** ([qdrant-deployment.yaml](../../03-distributed-finetuning/storage/qdrant-deployment.yaml), [pgvector-deployment.yaml](../../03-distributed-finetuning/storage/pgvector-deployment.yaml)): A multi-level expressway map for embeddings—top layers make huge geographic leaps, bottom layers walk street-by-street (`ef_construct`), finding nearest neighbors in $O(\log N)$ instead of scanning millions of rows.
  - **Evaluation Gate, OMS/Sigstore Signing & Atomic Rollback** ([model_eval_gate.py](../../03-distributed-finetuning/registry/model_eval_gate.py), [model_signing.py](../../03-distributed-finetuning/registry/model_signing.py), [storage_backend.py](../../03-distributed-finetuning/registry/storage_backend.py)): Every newly trained adapter must beat static thresholds (`verifiable_reward_rate` included) and the active production baseline, emit a detached **OpenSSF Model Signing (OMS / Sigstore v0.3)** DSSE provenance bundle, and pass `os.fsync` atomic `.tmp -> replace` before `RayService` ([ray_serve_app.py](../../03-distributed-finetuning/pipeline/ray_serve_app.py)) serves or $O(1)$-rolls it back.
