# 02: High-Throughput LLM Inference & Serving

Maps to: [02-llm-serving-stack](../../02-llm-serving-stack/README.md)

---

## 1. Prefill (TTFT) vs Decode (TPOT / ITL)

- **Beginner (Reading the Brief vs Typing the Reply)**:
  - **Prefill (`TTFT` — Time-To-First-Token)**: Reading a 20-page contract all at once before starting to speak. Your eyes scan pages in parallel (compute-heavy).
  - **Decode (`TPOT` — Time-Per-Output-Token)**: Speaking one word at a time. To choose word #501, you have to re-check your notes from words 1–500 (memory-bandwidth-heavy).
- **Intermediate (`GEMM` vs `GEMV`)**: Prefill executes parallel matrix-matrix multiplications (`GEMM`) that saturate GPU Tensor Cores. Decode runs sequential matrix-vector multiplications (`GEMV`) for 1 token per active sequence, moving gigabytes of weights and KV-cache over HBM per token.
- **Advanced (Inter-Token Latency & Goodput)**: In [bench_runner.py](../../02-llm-serving-stack/benchmarks/bench_runner.py), **ITL** tracks individual chunk arrival jitter while **SLO Goodput** measures the exact percentage of requests meeting *both* `TTFT <= 250ms` and `TPOT <= 50ms`.

---

## 2. KV-Cache & PagedAttention

- **Beginner (Notepad Margin vs Loose-Leaf Binder)**:
  - Without a KV-cache, generating a 1,000-word essay forces the model to re-read every previous word from scratch 1,000 times ($O(N^2)$ wasted work). Caching Keys and Values saves the scratchpad notes.
  - **Traditional Allocation**: Reserving a 2,000-page bound notebook for every customer even if they only write a haiku—60–80% of GPU memory sits empty and locked.
  - **PagedAttention (vLLM)**: Giving everyone loose-leaf 16-token sheets from a shared binder and keeping a small index card (block table) of which pages belong to whom. Memory waste drops under `4%`.
- **Intermediate (KV-Cache Scaling Math)**: For `Llama-3.1-8B` (FP16), each token consumes `128 KiB` of KV-cache (`64 GiB` at 8192 tokens x 64 concurrent users). Enabling `--kv-cache-dtype fp8` halves that to `32 GiB`, doubling concurrency.
- **Advanced (Prefix Sharing & Chunked Prefill)**:
  - **Chunked Prefill**: Slices a giant 16k-token incoming prompt into `2048`-token pieces interleaved with ongoing decode steps so one long prompt never freezes streaming replies for everyone else.
  - **RadixAttention & HiCache (SGLang)** ([engines/sglang/deployment.yaml](../../02-llm-serving-stack/engines/sglang/deployment.yaml)): Stores KV blocks in an LRU prefix tree with `--enable-hierarchical-cache` (HiCache), `--kv-cache-dtype fp8_e4m3`, and `--schedule-policy lpm` (Longest-Prefix-Match), letting multi-turn chats reuse shared system prompts across GPU/host tiers at near-zero prefill cost.

---

## 3. Multi-Engine Choices: vLLM V1 vs SGLang vs Triton + TensorRT-LLM

- **Beginner (Swiss Army Knife vs Prefix-Tree Specialist vs Custom Formula-1 Engine)**:
  - **vLLM V1 (`v0.15.0`)** ([engines/vllm/deployment.yaml](../../02-llm-serving-stack/engines/vllm/deployment.yaml)): Flexible general-purpose workhorse (`VLLM_USE_V1=1`, `VLLM_USE_V2_MODEL_RUNNER=1`) supporting almost every model day-one.
  - **SGLang (`v0.5.9`)**: Purpose-built for heavy shared prefixes, agent loops, and constrained JSON outputs (`--grammar-backend xgrammar`).
  - **Triton `25.12` + TensorRT-LLM & `trtllm-serve`** ([deployment.yaml](../../02-llm-serving-stack/engines/triton-trtllm/deployment.yaml), [trtllm-serve-nvfp4.yaml](../../02-llm-serving-stack/engines/triton-trtllm/trtllm-serve-nvfp4.yaml)): Ahead-of-time compiled C++/CUDA engine tuned specifically to one GPU chip (`trtllm-build` with ModelOpt `fp8`/`nvfp4`) for peak raw throughput, plus PyTorch-native `trtllm-serve` for Blackwell NVFP4.
- **Intermediate & Advanced**: Multi-node 70B+ serving ([multi-node-tp-pp.yaml](../../02-llm-serving-stack/engines/vllm/multi-node-tp-pp.yaml)) uses `LeaderWorkerSet` with `TP=8` intra-node (NVLink) and `PP=2` inter-node.

---

## 4. Quantization (FP8 vs NVFP4 vs AWQ) & Speculative Decoding (EAGLE-3)

- **Beginner (High-Res RAW Photo vs Smartly Compressed JPEG + Drafting Assistant)**:
  - **Quantization**: Storing model weights in 8-bit (`FP8`) or 4-bit (`NVFP4`/`AWQ`/`GPTQ`) instead of 16-bit (`BF16`) shrinks the truckload of data moved from HBM per generated token, cutting TPOT nearly in half ([quantization-matrix.yaml](../../02-llm-serving-stack/configs/quantization-matrix.yaml)).
  - **Speculative Decoding** ([speculative-deployment.yaml](../../02-llm-serving-stack/engines/vllm/speculative-deployment.yaml)): A fast junior intern (`Llama-3.2-1B` draft or **EAGLE-3** feature-fusion head via `--speculative-config`) drafts $K$ predicted next words quickly; the senior editor checks all $K$ words in *one single glance* (one parallel pass), keeping the matching prefix and fixing the first mistake without changing output quality.
- **Intermediate & Advanced**:
  - **Hardware Gate**: FP8 (`W8A8`) doubles compute only on Ada/Hopper (`Compute >= 8.9`) with native FP8 Tensor Cores; on Ampere A100, `awq_marlin` (`W4A16`) wins because it halves HBM bandwidth demand during decode. On **Blackwell (`B200`/`GB200`)**, microscaled **`NVFP4` (`FP4`)** shrinks weights ~3.7x vs BF16 natively in Tensor Cores.
  - **Batch Size Crossover & EAGLE-3**: Classic draft-model speculative decoding shines at low concurrency (bandwidth-bound) and loses speedups at high batch sizes; **EAGLE-3** fuses target hidden states directly into a lightweight draft head to cut draft overhead further.

---

## 5. Disaggregated Prefill / Decode & Constrained Decoding

- **Beginner (Separate Kitchen Prep Station & Plating Counter)**: When the same cook chops 100 pounds of onions (prefill) and plates delicate desserts (decode), desserts sit melting whenever a giant catering order arrives. Moving prep to dedicated **Prefill GPUs** and handing pre-chopped KV-cache trays over RDMA (**NIXL**) to dedicated **Decode GPUs** keeps dessert timing rock solid ([disaggregated-prefill-decode.md](../../02-llm-serving-stack/docs/disaggregated-prefill-decode.md)).
- **Intermediate & Advanced (FSM Constrained Decoding, `llm-d` GAIE v1 & NVIDIA Dynamo)**:
  - Compiling a JSON schema into a Finite State Machine (`xgrammar` via `--structured-outputs-config`) masks illegal token logits (`-inf`) before sampling, while SGLang jump-forward decoding skips GPU passes entirely for deterministic JSON syntax tokens.
  - Production Kubernetes clusters run **vLLM V1 + NIXL** orchestrated by **NVIDIA Dynamo** (`DynamoGraphDeployment` `nvidia.com/v1beta1` in [dynamo-disaggregated.yaml](../../02-llm-serving-stack/engines/vllm/dynamo-disaggregated.yaml)) or **`llm-d`** using GA **Gateway API Inference Extension (`inference.networking.k8s.io/v1`)** (`InferencePool` + `EndpointPickerConfig` in [inference-pool.yaml](../../02-llm-serving-stack/gateways/gaie-llm-d/inference-pool.yaml) and [epp-deployment.yaml](../../02-llm-serving-stack/gateways/gaie-llm-d/epp-deployment.yaml)) so Envoy routes each request to the pod holding its hot KV prefix.

---

## 6. Gateways, Semantic Caching & KEDA Autoscaling

- **Beginner (Smart Receptionist with FAQ Binder & Queue Sensor)**:
  - **Gateway** (`LiteLLM v1.68` / `Envoy AI Gateway`): Checks tenant API badges, enforces token rate limits, and splits traffic `80/20` between vLLM and SGLang.
  - **Semantic Cache** ([gateways/semantic-cache/proxy.py](../../02-llm-serving-stack/gateways/semantic-cache/proxy.py)): Checks a binder of recent answers with schema-isolated cache keys and SSE streaming passthrough. If a customer asks *"How does PagedAttention save VRAM?"* right after someone asked *"Explain PagedAttention KV-cache blocks"*, cosine similarity (`>= 0.90`) answers in 2 ms with zero GPU work.
  - **KEDA** ([keda-vllm-scaledobject.yaml](../../02-llm-serving-stack/scaling/keda-vllm-scaledobject.yaml), [keda-sglang-scaledobject.yaml](../../02-llm-serving-stack/scaling/keda-sglang-scaledobject.yaml)): Watches the waiting line (`vllm:num_requests_waiting > 5`, `sglang:num_queue_reqs`) and KV shelf capacity (`vllm:kv_cache_usage_perc > 0.85`, `sglang:token_usage`) instead of CPU/RAM—because engines pre-allocate 90% of VRAM at startup even with zero users.
