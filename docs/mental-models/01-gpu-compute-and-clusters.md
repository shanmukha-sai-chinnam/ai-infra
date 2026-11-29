# 01: GPU Compute, Networking & Kubernetes Clusters

Maps to: [01-gpu-cluster-blueprint](../../01-gpu-cluster-blueprint/README.md)

---

## 1. CPU vs GPU & CUDA Warps/Blocks

- **Beginner (Master Chef vs 10,000 Line Cooks)**: A CPU is a Michelin-star chef with huge recipe binders (large L1/L2/L3 caches, complex branch predictors) who cooks one intricate dish sequentially at blinding speed. A GPU is an arena of 10,000 line cooks (CUDA cores / Tensor Cores) who do not improvise well on branches (`if/else`), but can chop 10,000 identical onions on the exact same beat.
- **Intermediate (SIMT Execution)**: CUDA groups 32 threads into a **Warp** executing in lockstep (Single Instruction, Multiple Threads). Thread blocks share fast on-chip **Shared Memory** (SRAM) and coordinate without touching slow off-chip VRAM.
- **Advanced (Occupancy & Warp Divergence)**: If half a warp branches into `if` and half into `else`, the hardware serializes both paths, halving throughput. In [vector_add.cu](../../01-gpu-cluster-blueprint/system/cuda/vector_add.cu), grid-stride loops keep all SMs saturated while coalescing 128-byte aligned global memory reads.

---

## 2. The Roofline Model (Compute-Bound vs Memory-Bandwidth Bound)

- **Beginner (Factory Machines vs Delivery Trucks)**: A car factory can stamp 1,000 doors per hour (Compute FLOPs), but if the loading dock only fits 50 doors per hour (HBM Memory Bandwidth), the stamping press sits idle 95% of the time waiting for trucks.
- **Intermediate (Arithmetic Intensity)**: $\text{AI} = \frac{\text{FLOPs}}{\text{Bytes transferred}}$. Dividing peak Tensor Core FLOP/s by peak HBM bandwidth gives the **Ridge Point** (~`295 FLOPs/byte` on an H100 SXM). Kernels left of the ridge point are starved for memory bandwidth; kernels right of it saturate compute.
- **Advanced (Kernel Fusion)**: Every unfused PyTorch operation (`x * w`, then `LayerNorm`, then `SiLU`) writes intermediate tensors out to HBM and reads them back. Fused Triton/FlashAttention kernels keep tiles inside SRAM registers, climbing up the Roofline ceiling. See [fused_rmsnorm_rope.py](../../01-gpu-cluster-blueprint/system/triton/fused_rmsnorm_rope.py) and [profiling-and-nccl-internals.md](../../01-gpu-cluster-blueprint/docs/profiling-and-nccl-internals.md).

---

## 3. Linux Kernel Tuning, HugePages & `mmap`

- **Beginner (Moving Houses in Shoeboxes vs Shipping Containers)**: Default Linux allocates RAM in 4 KiB pages (shoeboxes). Loading a 140 GiB model across 4 KiB pages creates 36 million address lookups in the CPU's Translation Lookaside Buffer (TLB). Switching to 2 MiB **HugePages** packs memory into shipping containers—512x fewer address lookups.
- **Intermediate (THP Stalls & `vm.max_map_count`)**: Linux Transparent Huge Pages (`always`) periodically freezes threads via `khugepaged` to defragment RAM into 2 MiB blocks, spiking tail latency. Setting `madvise` stops unsolicited pauses while allowing explicit opt-in. Raising `vm.max_map_count` to `2097152` lets `safetensors` and Ray map thousands of tensor slices simultaneously.
- **Advanced (Network Buffers & NUMA)**: In [99-ai-gpu-node.conf](../../01-gpu-cluster-blueprint/system/sysctl/99-ai-gpu-node.conf), `net.core.rmem_max=134217728` (128 MiB) + `bbr` + `tcp_slow_start_after_idle=0` prevent TCP congestion windows from collapsing during inter-step training pauses, while `kernel.numa_balancing=0` keeps pinned GPU DMA buffers anchored to the PCIe root complex socket.

---

## 4. NVIDIA Container Toolkit & CDI

- **Beginner (Universal Power Adapter)**: A Docker container is a sealed shipping crate. Putting a GPU driver inside every crate would bloat images by gigabytes and break whenever host kernels update. `nvidia-ctk` acts as a standardized wall outlet (**Container Device Interface / CDI**) that plugs host `/dev/nvidia*` silicon cleanly into any container at boot.
- **Intermediate (`containerd` Runtime Shim)**: `nvidia-ctk cdi generate` writes `/etc/cdi/nvidia.yaml` enumerating driver `.so` libraries and device nodes ([configure-containerd.sh](../../01-gpu-cluster-blueprint/system/nvidia-ctk/configure-containerd.sh)).
- **Advanced (MIG UUID Injection)**: CDI targets granular hardware slices (`nvidia.com/gpu=0:1`) identically to full cards without custom OCI hooks.

---

## 5. Interconnects: PCIe vs NVLink vs RDMA/EFA

- **Beginner (Sidewalk vs 12-Lane Autobahn vs Airport Tunnel)**:
  - **PCIe**: Two-lane road passing through the CPU traffic light (`~32–64 GB/s`).
  - **NVLink / NVSwitch**: Private 12-lane underground tunnel connecting all 8 GPUs directly inside a single server (`900 GB/s` on H100).
  - **RDMA (RoCEv2 / InfiniBand / EFA)**: Direct pneumatic tube between GPU memory on Machine A and GPU memory on Machine B, skipping both OS kernels completely.
- **Intermediate (NCCL Collectives)**: `AllReduce` sums gradients across all GPUs. **Ring AllReduce** passes chunks around a circle ($2(N-1)$ hops, bandwidth-optimal for big payloads); **Tree AllReduce** aggregates hierarchically ($O(\log N)$ latency, optimal for small messages).
- **Advanced (Topology Placement)**: [audit_gpu_topology.sh](../../01-gpu-cluster-blueprint/system/cuda/audit_gpu_topology.sh) checks `nvidia-smi topo -m` for `NV#` (NVLink) vs `SYS` (cross-CPU QPI/UPI bounce). Crossing NUMA `SYS` links during Tensor Parallelism cuts throughput by 3x–5x.

---

## 6. Exclusive GPU vs MIG vs Time-Slicing

- **Beginner (Private House vs Townhouse Duplex vs Timeshare Condo)**:
  - **Exclusive GPU**: You own the whole house. Loud music never bothers anyone.
  - **MIG (Multi-Instance GPU)**: Concrete fireproof walls and separate plumbing inside one building ([mig-config.yaml](../../01-gpu-cluster-blueprint/k8s/mig-config.yaml)). If Tenant A floods their `1g.10gb` bathroom, Tenant B's `3g.40gb` apartment stays completely dry.
  - **Time-Slicing**: Four people sharing one apartment on alternating 15-minute shifts ([timeslicing-config.yaml](../../01-gpu-cluster-blueprint/k8s/timeslicing-config.yaml)). Cheap for dev, but one tenant leaving garbage in VRAM crashes everyone with Out-Of-Memory.
- **Intermediate & Advanced**: MIG partitions both Streaming Multiprocessors and physical DRAM controllers on Ampere/Hopper. Time-slicing sets `failRequestsGreaterThanOne: true` so a pod cannot request `nvidia.com/gpu: 2` and mistake virtual replicas for two physical GPUs.

---

## 7. Kueue v1beta2 TAS, DRA GA & DCGM Telemetry

- **Beginner (Restaurant Reservation for 8 vs Single-Seat Walk-Ins)**: Default Kubernetes seats guests one by one as chairs open. If an 8-person training job gets 6 chairs and waits for 2 more while another 8-person job grabs the remaining 6 chairs across the room, both groups starve forever (**Deadlock**). **Kueue `kueue.x-k8s.io/v1beta2`** ([kueue-gang-scheduling.yaml](../../01-gpu-cluster-blueprint/k8s/kueue-gang-scheduling.yaml)) holds everyone at the host stand until all 8 seats open together—and with **Topology-Aware Scheduling (TAS)** (`datacenter-nvlink-topology`), seats them on the same NVLink/rack island.
- **Intermediate & Advanced (DCGM, NPD & XIDs)**: DCGM ([prometheus-values.yaml](../../01-gpu-cluster-blueprint/k8s/telemetry/prometheus-values.yaml)) polls silicon counters every 2–5s, exposing `DCGM_FI_PROF_NVLINK_TX_BYTES`, model-aware `GPUPowerCapThrottling`, VRAM `>95%`, idle waste (`util < 5%`), and `DCGM_FI_DEV_XID_ERRORS`, paired with Node Problem Detector `v1.37.0` ([node-problem-detector-gpu.yaml](../../01-gpu-cluster-blueprint/k8s/node-problem-detector-gpu.yaml)) separating fatal XIDs (`31/43/48/63/64/69/74/79/95/119/120/140`) from contained ECC rules (`92/94`).
- **Frontier (Kubernetes 1.35 DRA GA & Blackwell `ComputeDomain`)**: Instead of opaque `nvidia.com/gpu: 8` integers, GA **Dynamic Resource Allocation (`resource.k8s.io/v1`)** with `GpuConfig` (`resource.nvidia.com/v1beta1`) ([dra-gpu-resourceclaim.yaml](../../01-gpu-cluster-blueprint/k8s/dra-gpu-resourceclaim.yaml)) lets pods filter GPUs with CEL expressions (`architecture == "Blackwell"`), reserve `blackwell-nvl72-gpu-claim`, and bind multi-node NVLink islands via controller-managed NVIDIA **`ComputeDomain`** + IMEX memory-exchange channels coordinated with Kueue `deviceClassMappings`.
