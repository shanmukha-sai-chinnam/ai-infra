#!/usr/bin/env bash
set -euo pipefail

echo "============================================================"
echo " AI Infrastructure Mastery Roadmap: Environment Verification"
echo "============================================================"

check_cmd() {
  local cmd="$1"
  local required="$2"
  if command -v "$cmd" >/dev/null 2>&1; then
    local path
    path="$(command -v "$cmd")"
    echo "[OK] Found $cmd: $path"
  else
    if [ "$required" = "true" ]; then
      echo "[ERROR] Missing REQUIRED command: $cmd"
      return 1
    else
      echo "[WARN] Optional command missing: $cmd"
    fi
  fi
  return 0
}

MISSING=0

echo ""
echo "--- 1. Container & Cluster Tooling ---"
check_cmd "docker" "true" || MISSING=$((MISSING + 1))
check_cmd "kind" "false" || true
check_cmd "kubectl" "true" || MISSING=$((MISSING + 1))
check_cmd "helm" "false" || true
check_cmd "k9s" "false" || true
check_cmd "kubeconform" "false" || true

echo ""
echo "--- 2. Infrastructure as Code & Security ---"
check_cmd "tofu" "false" || check_cmd "terraform" "false" || true
check_cmd "tflint" "false" || true
check_cmd "trivy" "false" || true

echo ""
echo "--- 3. Languages, Python & Benchmarking Tooling ---"
check_cmd "go" "false" || true
check_cmd "python3" "true" || MISSING=$((MISSING + 1))
check_cmd "uv" "true" || MISSING=$((MISSING + 1))
check_cmd "k6" "false" || true
check_cmd "locust" "false" || true

echo ""
echo "--- 4. Task Runners & Utilities ---"
check_cmd "just" "false" || true
check_cmd "jq" "true" || MISSING=$((MISSING + 1))
check_cmd "yq" "false" || true

echo ""
echo "--- 5. Hardware & Acceleration Status ---"
if [ -e "/dev/dxg" ]; then
  echo "[OK] WSL2 DirectX GPU bridge /dev/dxg present."
else
  echo "[INFO] No /dev/dxg detected. Operating in CPU simulation mode."
fi

if command -v nvidia-smi >/dev/null 2>&1; then
  echo "[OK] NVIDIA SMI available:"
  nvidia-smi -L || true
else
  echo "[INFO] nvidia-smi not detected in PATH. Local development will use CPU-fallback and mock DCGM exporters."
fi

echo ""
if [ "$MISSING" -gt 0 ]; then
  echo "[STATUS] $MISSING required tools are missing. Enter the Nix devShell via 'nix develop' to load all dependencies."
  exit 1
else
  echo "[STATUS] All required tools verified. Local environment is ready."
fi
