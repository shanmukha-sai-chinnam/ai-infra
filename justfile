set shell := ["bash", "-uc"]

default:
  @just --list

check:
  @bash shared/scripts/verify-prerequisites.sh

tofu-fmt:
  tofu -chdir=01-gpu-cluster-blueprint/terraform fmt -check -recursive

validate-workspace:
  bash 01-gpu-cluster-blueprint/tests/validate_manifests.sh
  uv run --no-project --with pyyaml python3 shared/scripts/validate-workspace.py

kube-validate:
  kubeconform -strict -ignore-missing-schemas -ignore-filename-pattern '.*(values\.yaml|dashboard\.json)$' -summary 01-gpu-cluster-blueprint/k8s/ 01-gpu-cluster-blueprint/local/mock-dcgm/daemonset.yaml
  kubeconform -strict -ignore-missing-schemas -summary 02-llm-serving-stack/engines/ 02-llm-serving-stack/gateways/ 02-llm-serving-stack/scaling/ 02-llm-serving-stack/k8s/
  kubeconform -strict -ignore-missing-schemas -ignore-filename-pattern 'kuberay-values\.yaml' -summary 03-distributed-finetuning/ray/ 03-distributed-finetuning/storage/
  kubeconform -strict -ignore-missing-schemas -summary 04-production-reliability-finops/spot/spot-termination-handler.yaml 04-production-reliability-finops/security/

security-scan:
  trivy config --skip-version-check --exit-code 1 --severity HIGH,CRITICAL --ignorefile .trivyignore.yaml .
  tflint --chdir=01-gpu-cluster-blueprint/terraform

lint:
  uv run --no-project --with ruff ruff check 01-gpu-cluster-blueprint 02-llm-serving-stack 03-distributed-finetuning 04-production-reliability-finops shared
  @if command -v alejandra >/dev/null 2>&1; then alejandra --check flake.nix; fi
  @while IFS= read -r -d '' shfile; do bash -n "$shfile"; done < <(find . -maxdepth 4 -name '*.sh' -not -path '*/.git/*' -print0)

smoke-local:
  python3 01-gpu-cluster-blueprint/system/triton/fused_rmsnorm_rope.py --hidden-dim 1024 --tokens 512 --dtype bf16
  python3 01-gpu-cluster-blueprint/system/storage/gds_io_bench.py --json
  python3 02-llm-serving-stack/benchmarks/kv_cache_planner.py --model llama-3.1-70b --gpu h100-80gb --tp 4 --weight-quant fp8 --kv-dtype fp8
  python3 02-llm-serving-stack/benchmarks/kv_cache_planner.py --model llama-3.3-70b --gpu gb200-192gb --tp 4 --weight-quant nvfp4 --kv-dtype fp8
  python3 02-llm-serving-stack/benchmarks/kv_tier_simulator.py --json
  uv run --no-project --with pydantic python3 03-distributed-finetuning/pipeline/memory_estimator.py --params-b 8.03 --dp 8 --precision mxfp8 --compare-all
  python3 03-distributed-finetuning/pipeline/parallel_5d_planner.py --json
  python3 03-distributed-finetuning/pipeline/async_rl_sync.py --json
  tmpdir=$(mktemp -d) && trap 'rm -rf "$tmpdir"' EXIT && uv run --no-project --with pydantic --with boto3 --with httpx --with pyyaml python3 03-distributed-finetuning/pipeline/orchestrator.py --workdir "$tmpdir" --version v1.1.0 --fuzzy-dedup
  tmpdir=$(mktemp -d) && trap 'rm -rf "$tmpdir"' EXIT && uv run --no-project --with pydantic --with boto3 --with httpx --with pyyaml python3 03-distributed-finetuning/pipeline/orchestrator.py --workdir "$tmpdir" --version v1.2.0 --mode grpo --min-rlvr 0.5
  python3 04-production-reliability-finops/finops/cost-per-token-calculator.py --compare-all --include-next-gen --quant nvfp4
  python3 04-production-reliability-finops/finops/cost-per-token-calculator.py --hourly-rate 1.21 --tps 123.5 --break-even-api-usd 4.0
  python3 04-production-reliability-finops/finops/goodput_idle_auditor.py --demo
  python3 04-production-reliability-finops/spot/durable_agent_runner.py --demo
  python3 04-production-reliability-finops/observability/otel_genai_evaluator.py --demo
  python3 04-production-reliability-finops/security/gateway_pipeline.py --prompt "Summarize inference latency for ops@example.com." --tenant tenant-smoke

kind-up:
  kind create cluster --config 01-gpu-cluster-blueprint/local/kind-cluster.yaml --name ai-infra
  kubectl cluster-info --context kind-ai-infra

kind-down:
  kind delete cluster --name ai-infra

kind-build-images:
  docker build -t ai-infra/mock-dcgm:local 01-gpu-cluster-blueprint/local/mock-dcgm
  docker build -t ai-infra/mock-vllm:local 02-llm-serving-stack/engines/mock_engine
  docker build -t ai-infra/semantic-cache:local 02-llm-serving-stack/gateways/semantic-cache

kind-e2e:
  bash shared/scripts/kind-e2e-smoke.sh

telemetry-up:
  kubectl apply -f 01-gpu-cluster-blueprint/k8s/namespaces.yaml
  kubectl apply -f 01-gpu-cluster-blueprint/local/mock-dcgm/daemonset.yaml
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts || true
  helm repo update
  helm upgrade --install prometheus prometheus-community/kube-prometheus-stack \
    --namespace telemetry \
    -f 01-gpu-cluster-blueprint/k8s/telemetry/prometheus-values.yaml
  kubectl apply -f 01-gpu-cluster-blueprint/k8s/telemetry/dcgm-servicemonitor.yaml

telemetry-down:
  helm uninstall prometheus --namespace telemetry || true
  kubectl delete namespace telemetry --ignore-not-found=true

serving-up:
  kubectl apply -f 02-llm-serving-stack/k8s/namespace.yaml
  kubectl apply -f 02-llm-serving-stack/engines/vllm/mock-deployment.yaml
  kubectl apply -f 02-llm-serving-stack/gateways/litellm/deployment.yaml
  helm repo add kedacore https://kedacore.github.io/charts || true
  helm repo update
  helm upgrade --install keda kedacore/keda --namespace keda --create-namespace
  kubectl apply -f 02-llm-serving-stack/scaling/keda-vllm-scaledobject.yaml

serving-down:
  helm uninstall keda --namespace keda || true
  kubectl delete namespace serving --ignore-not-found=true

ray-up:
  helm repo add kuberay https://ray-project.github.io/kuberay-helm/ || true
  helm repo update
  helm upgrade --install kuberay-operator kuberay/kuberay-operator \
    --namespace ray-system --create-namespace \
    -f 03-distributed-finetuning/ray/kuberay-values.yaml
  kubectl apply -f 03-distributed-finetuning/ray/ray-cluster-local.yaml

ray-down:
  kubectl delete -f 03-distributed-finetuning/ray/ray-cluster-local.yaml --ignore-not-found=true
  helm uninstall kuberay-operator --namespace ray-system || true

finops-matrix QUANT="fp8":
  python3 04-production-reliability-finops/finops/cost-per-token-calculator.py --compare-all --quant {{QUANT}}

test-gpu:
  @if python3 -c "import torch, pytest" >/dev/null 2>&1; then \
    (cd 01-gpu-cluster-blueprint && python3 -m pytest -v -m gpu tests/test_gpu_runtime.py) && \
    (cd 03-distributed-finetuning && python3 -m pytest -v -m gpu tests/test_gpu_fsdp2.py); \
  else \
    (cd 01-gpu-cluster-blueprint && uv run --no-project --with prometheus-client --with pyyaml --with pytest pytest -v -m gpu tests/) && \
    (cd 03-distributed-finetuning && uv run --no-project --with pydantic --with boto3 --with httpx --with pyyaml --with pytest pytest -v -m gpu tests/); \
  fi

test-all: validate-workspace lint
  (cd 02-llm-serving-stack/gateways/gaie-llm-d/epp-go && go vet ./... && go test -v -race ./...)
  uv run --no-project --with prometheus-client --with pyyaml --with pytest pytest -v 01-gpu-cluster-blueprint/tests/
  uv run --no-project --with fastapi --with uvicorn --with httpx --with pydantic --with prometheus-client --with pyyaml --with pytest pytest -v 02-llm-serving-stack/tests/
  uv run --no-project --with pydantic --with boto3 --with httpx --with pyyaml --with pytest pytest -v 03-distributed-finetuning/tests/
  uv run --no-project --with pytest pytest -v 04-production-reliability-finops/tests/
