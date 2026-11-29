# Tutorial 00: Zero to First GPU Container & Local Cluster Sandbox

This starting ramp takes you from bare Linux process isolation (cgroups and namespaces) through GPU containerization with `nvidia-ctk` and the Container Device Interface (CDI), and launches your local-first Kubernetes + Mock DCGM sandbox without requiring cloud GPU spend.

```mermaid
flowchart LR
    HOST["Linux Host Kernel\n(cgroups v2 + namespaces + NVIDIA Driver)"] --> CTK["nvidia-ctk + CDI\n(/etc/cdi/nvidia.yaml)"]
    CTK --> CONT["Container Runtime\n(Docker / containerd)"]
    CONT --> KIND["Kind 3-Node Cluster\n(just kind-up)"]
    KIND --> TELEM["Mock DCGM + Prometheus + Grafana\n(just telemetry-up)"]
    TELEM --> SMOKE["CPU Diagnostics\n(just smoke-local)"]
    SMOKE --> P1["Phase 1: CUDA, Triton & K8s GPU\n(01-gpu-cluster-blueprint)"]
```

---

## 1. Why Containers Need Help to See a GPU

A Linux container is **not** a virtual machine. It is a regular Linux process constrained by two kernel primitives:

1. **Namespaces** isolate *what a process can see*:
   - `pid`: separate PID tree (container PID 1).
   - `net`: isolated network interfaces, routing tables, and sockets.
   - `mnt`: private root filesystem (`overlayfs`).
   - `ipc`, `uts`, `user`: isolated SysV IPC/shared memory, hostname, and UID mappings.
2. **cgroups v2** (`cgroup.controllers`) enforce *how much a process can consume*:
   - `cpu.max` and `memory.max` bound CPU shares and host RAM.
   - Device controller rules restrict access to `/dev/*` character/block nodes.

Because containers share the host Linux kernel, a containerized PyTorch or vLLM process still relies on the **host NVIDIA kernel driver** (`nvidia.ko`, `nvidia-uvm.ko`) and device nodes (`/dev/nvidia0`, `/dev/nvidiactl`, `/dev/nvidia-uvm`, `/dev/nvidia-modeset`). Standard OCI runtimes (`runc`, `crun`) know how to mount rootfs and set memory cgroups, but they do not know which NVIDIA driver `.so` libraries or GPU device nodes to inject into the container mount namespace.

---

## 2. Docker, `nvidia-ctk`, and the Container Device Interface (CDI)

Historically, container runtimes relied on custom prestart hooks (`nvidia-container-runtime`) that hard-coded bind mounts inside `config.json`. Modern Kubernetes (`containerd` 1.7+/2.0+) and Docker environments standardize GPU injection through **Container Device Interface (CDI)**:

1. **Driver Decoupling**: The host generates a declarative JSON/YAML spec at `/etc/cdi/nvidia.yaml` listing exact device nodes and driver shared libraries matching the host kernel module. Application images only ship user-space CUDA toolkits, avoiding host-driver ABI drift.
2. **Runtime Configuration**: Inspect [configure-containerd.sh](../01-gpu-cluster-blueprint/system/nvidia-ctk/configure-containerd.sh) to see the exact production steps:

```bash
# Preview containerd + CDI setup without modifying your host
DRY_RUN=true bash 01-gpu-cluster-blueprint/system/nvidia-ctk/configure-containerd.sh
```

The underlying commands executed on a real GPU node are:

```bash
# 1. Register nvidia runtime with containerd
sudo nvidia-ctk runtime configure --runtime=containerd --config=/etc/containerd/config.toml --set-as-default

# 2. Generate the host-specific CDI device manifest
sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml

# 3. Verify exposed CDI devices (e.g. nvidia.com/gpu=all, nvidia.com/gpu=0)
nvidia-ctk cdi list
```

On a workstation with Docker and an NVIDIA GPU, a CDI-backed container test looks like:

```bash
# Verify GPU device injection into an isolated container
docker run --rm --device nvidia.com/gpu=all ubuntu:24.04 nvidia-smi
```

No local GPU? Proceed directly to Section 3—80% of this repository runs locally on CPU-only laptops using Kind, Mock DCGM, and pure-Python systems simulators.

---

## 3. Booting the Local-First Sandbox (`Kind` + Telemetry + Smoke Checks)

Enter the hermetic Nix development shell (`flake.nix`) so `kind`, `kubectl`, `helm`, `kubeconform`, `tofu`, `trivy`, `go`, `uv`, and `just` are pinned and reproducible:

```bash
nix develop
just check
```

### Step 3.1: Spin Up the 3-Node Kind Cluster and DCGM Telemetry

Look at [kind-cluster.yaml](../01-gpu-cluster-blueprint/local/kind-cluster.yaml) (`1` control-plane + `2` worker nodes, exposing `:3000` for Grafana and `:9090` for Prometheus) and run:

```bash
# 1. Create the 3-node Kind cluster and deploy Mock DCGM + kube-prometheus-stack
just kind-up && just telemetry-up && just smoke-local
```

What each command does:
- `just kind-up`: provisions `kind-ai-infra` and verifies `kubectl cluster-info --context kind-ai-infra`.
- `just telemetry-up`: creates namespaces ([namespaces.yaml](../01-gpu-cluster-blueprint/k8s/namespaces.yaml)), deploys the Mock DCGM DaemonSet ([daemonset.yaml](../01-gpu-cluster-blueprint/local/mock-dcgm/daemonset.yaml)), installs `kube-prometheus-stack`, and applies [dcgm-servicemonitor.yaml](../01-gpu-cluster-blueprint/k8s/telemetry/dcgm-servicemonitor.yaml).
- `just smoke-local`: executes all CPU-runnable Roofline, KV-cache, storage, 5D/RL, durable replay, OTel eval, and FinOps diagnostic CLIs locally.

### Step 3.2: Inspect Live Cluster Pods & Clean Up

```bash
# Inspect telemetry pods and mock DCGM DaemonSet
kubectl get pods -n telemetry

# Optional: run full offline Kind E2E (builds mock-dcgm, mock-vllm, semantic-cache images)
just kind-build-images
USE_LOCAL_IMAGES=true just kind-e2e

# Tear down telemetry and Kind cluster when finished
just telemetry-down && just kind-down
```

---

## 4. Handoff into Phase 1

Once `just check` and `just smoke-local` pass cleanly, you are ready for Phase 1:

1. Read the intuitive systems mental model first: [01: GPU Compute, Networking & Clusters](../docs/mental-models/01-gpu-compute-and-clusters.md).
2. Start the Phase 1 tutorial track: [01 — Linux Kernel, CUDA & First Triton Kernel](../01-gpu-cluster-blueprint/tutorials/01-linux-cuda-first-kernel.md) (or browse the full [Phase 1 Tutorials Index](../01-gpu-cluster-blueprint/tutorials/README.md)).
3. Return to the [Master Tutorials Index](README.md) anytime to track progress across Phases 1–4.
