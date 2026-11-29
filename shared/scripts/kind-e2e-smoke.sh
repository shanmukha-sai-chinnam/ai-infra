#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLUSTER_NAME="${KIND_CLUSTER_NAME:-ai-infra}"
KEEP_CLUSTER="${KEEP_CLUSTER:-false}"
USE_LOCAL_IMAGES="${USE_LOCAL_IMAGES:-false}"
MOCK_DCGM_IMAGE="${MOCK_DCGM_IMAGE:-ai-infra/mock-dcgm:local}"
MOCK_VLLM_IMAGE="${MOCK_VLLM_IMAGE:-ai-infra/mock-vllm:local}"
SEMANTIC_CACHE_IMAGE="${SEMANTIC_CACHE_IMAGE:-ai-infra/semantic-cache:local}"
DCGM_LOCAL_PORT="${DCGM_LOCAL_PORT:-19400}"
VLLM_LOCAL_PORT="${VLLM_LOCAL_PORT:-18000}"
CACHE_LOCAL_PORT="${CACHE_LOCAL_PORT:-14001}"

export KUBECONFIG="${KUBECONFIG:-${ROOT_DIR}/.kube/config}"
mkdir -p "$(dirname "${KUBECONFIG}")"

TMP_DIR="$(mktemp -d)"
CREATED_CLUSTER="false"
PF_PIDS=()

cleanup() {
  local rc=$?
  for pid in "${PF_PIDS[@]:-}"; do
    if [ -n "${pid}" ] && kill -0 "${pid}" >/dev/null 2>&1; then
      kill "${pid}" >/dev/null 2>&1 || true
      wait "${pid}" >/dev/null 2>&1 || true
    fi
  done

  if [ "${CREATED_CLUSTER}" = "true" ] && [ "${KEEP_CLUSTER}" != "true" ]; then
    echo "[cleanup] Deleting Kind cluster '${CLUSTER_NAME}'..."
    kind delete cluster --name "${CLUSTER_NAME}" >/dev/null 2>&1 || true
  elif [ "${KEEP_CLUSTER}" != "true" ]; then
    kubectl delete deployment/semantic-cache service/semantic-cache configmap/semantic-cache-src \
      -n serving --ignore-not-found=true >/dev/null 2>&1 || true
  fi

  rm -rf "${TMP_DIR}"
  exit "${rc}"
}
trap cleanup EXIT INT TERM

require_cmd() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "[ERROR] Required command '$1' not found. Run inside 'nix develop'." >&2
    exit 1
  fi
}

wait_for_http() {
  local url="$1"
  local attempts="${2:-30}"
  for _ in $(seq 1 "${attempts}"); do
    if curl -fsS "${url}" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  echo "[ERROR] Timed out waiting for ${url}" >&2
  return 1
}

require_cmd docker
require_cmd kind
require_cmd kubectl
require_cmd curl
require_cmd python3
require_cmd uv

if ! docker info >/dev/null 2>&1; then
  echo "[ERROR] Docker daemon is not running or unreachable." >&2
  exit 1
fi

if [ "${USE_LOCAL_IMAGES}" = "true" ]; then
  echo "=== 0. Building Pre-Baked Local Images (Offline Mode) ==="
  docker build -t "${MOCK_DCGM_IMAGE}" "${ROOT_DIR}/01-gpu-cluster-blueprint/local/mock-dcgm"
  docker build -t "${MOCK_VLLM_IMAGE}" "${ROOT_DIR}/02-llm-serving-stack/engines/mock_engine"
  docker build -t "${SEMANTIC_CACHE_IMAGE}" "${ROOT_DIR}/02-llm-serving-stack/gateways/semantic-cache"
fi

echo "=== 1. Ensuring Kind Cluster '${CLUSTER_NAME}' ==="
if kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  echo "[OK] Reusing existing Kind cluster '${CLUSTER_NAME}'."
  kubectl config use-context "kind-${CLUSTER_NAME}" >/dev/null
else
  kind create cluster \
    --config "${ROOT_DIR}/01-gpu-cluster-blueprint/local/kind-cluster.yaml" \
    --name "${CLUSTER_NAME}"
  CREATED_CLUSTER="true"
fi
kubectl wait --for=condition=Ready nodes --all --timeout=180s

if [ "${USE_LOCAL_IMAGES}" = "true" ]; then
  echo "=== 1b. Loading Local Images into Kind Cluster '${CLUSTER_NAME}' ==="
  kind load docker-image "${MOCK_DCGM_IMAGE}" "${MOCK_VLLM_IMAGE}" "${SEMANTIC_CACHE_IMAGE}" --name "${CLUSTER_NAME}"
fi

echo "=== 2. Deploying Mock DCGM Telemetry & Mock vLLM Engine ==="
kubectl apply -f "${ROOT_DIR}/01-gpu-cluster-blueprint/k8s/namespaces.yaml"
kubectl apply -f "${ROOT_DIR}/02-llm-serving-stack/k8s/namespace.yaml"
if [ "${USE_LOCAL_IMAGES}" = "true" ]; then
  uv run --no-project --with pyyaml python3 - "${ROOT_DIR}/01-gpu-cluster-blueprint/local/mock-dcgm/daemonset.yaml" "${MOCK_DCGM_IMAGE}" "python3,/app/exporter.py" <<'PY' | kubectl apply -f -
import json
import sys
import yaml

docs = [d for d in yaml.safe_load_all(open(sys.argv[1], encoding="utf-8")) if d]
image, cmd = sys.argv[2], sys.argv[3].split(",")
for doc in docs:
    if doc.get("kind") in {"DaemonSet", "Deployment"}:
        pod_spec = doc["spec"]["template"]["spec"]
        container = pod_spec["containers"][0]
        container["image"] = image
        container["imagePullPolicy"] = "IfNotPresent"
        container["command"] = cmd
        container["volumeMounts"] = [vm for vm in container.get("volumeMounts", []) if vm.get("mountPath") != "/app"]
        if not container["volumeMounts"]:
            container.pop("volumeMounts", None)
        pod_spec["volumes"] = [v for v in pod_spec.get("volumes", []) if v.get("name") != "app-dir"]
        if not pod_spec["volumes"]:
            pod_spec.pop("volumes", None)
print(json.dumps({"apiVersion": "v1", "kind": "List", "items": docs}))
PY
  uv run --no-project --with pyyaml python3 - "${ROOT_DIR}/02-llm-serving-stack/engines/vllm/mock-deployment.yaml" "${MOCK_VLLM_IMAGE}" "python3,server.py" <<'PY' | kubectl apply -f -
import json
import sys
import yaml

docs = [d for d in yaml.safe_load_all(open(sys.argv[1], encoding="utf-8")) if d]
image, cmd = sys.argv[2], sys.argv[3].split(",")
for doc in docs:
    if doc.get("kind") in {"DaemonSet", "Deployment"}:
        pod_spec = doc["spec"]["template"]["spec"]
        container = pod_spec["containers"][0]
        container["image"] = image
        container["imagePullPolicy"] = "IfNotPresent"
        container["command"] = cmd
        container["volumeMounts"] = [vm for vm in container.get("volumeMounts", []) if vm.get("mountPath") != "/app"]
        if not container["volumeMounts"]:
            container.pop("volumeMounts", None)
        pod_spec["volumes"] = [v for v in pod_spec.get("volumes", []) if v.get("name") != "app-workdir"]
        if not pod_spec["volumes"]:
            pod_spec.pop("volumes", None)
print(json.dumps({"apiVersion": "v1", "kind": "List", "items": docs}))
PY
else
  kubectl apply -f "${ROOT_DIR}/01-gpu-cluster-blueprint/local/mock-dcgm/daemonset.yaml"
  kubectl apply -f "${ROOT_DIR}/02-llm-serving-stack/engines/vllm/mock-deployment.yaml"
fi

kubectl -n telemetry rollout status daemonset/mock-dcgm-exporter --timeout=240s
kubectl -n serving rollout status deployment/vllm-mock-engine --timeout=240s

echo "=== 3. Deploying Semantic Cache Proxy ==="
if [ "${USE_LOCAL_IMAGES}" = "true" ]; then
  cat <<EOF | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: semantic-cache
  namespace: serving
  labels:
    app.kubernetes.io/name: semantic-cache
spec:
  replicas: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: semantic-cache
  template:
    metadata:
      labels:
        app.kubernetes.io/name: semantic-cache
    spec:
      securityContext:
        runAsNonRoot: true
        runAsUser: 10001
        runAsGroup: 10001
        seccompProfile:
          type: RuntimeDefault
      containers:
        - name: proxy
          image: ${SEMANTIC_CACHE_IMAGE}
          imagePullPolicy: IfNotPresent
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            capabilities:
              drop: ["ALL"]
          env:
            - name: UPSTREAM_URL
              value: "http://vllm-engine.serving.svc.cluster.local:8000"
            - name: PORT
              value: "4001"
          command: ["python3", "/app/proxy.py"]
          ports:
            - name: http
              containerPort: 4001
          readinessProbe:
            httpGet:
              path: /health
              port: 4001
            initialDelaySeconds: 5
            periodSeconds: 5
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
---
apiVersion: v1
kind: Service
metadata:
  name: semantic-cache
  namespace: serving
  labels:
    app.kubernetes.io/name: semantic-cache
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 4001
      targetPort: 4001
  selector:
    app.kubernetes.io/name: semantic-cache
EOF
else
  kubectl -n serving create configmap semantic-cache-src \
    --from-file=proxy.py="${ROOT_DIR}/02-llm-serving-stack/gateways/semantic-cache/proxy.py" \
    --dry-run=client -o yaml | kubectl apply -f -

  cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: semantic-cache
  namespace: serving
  labels:
    app.kubernetes.io/name: semantic-cache
spec:
  replicas: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: semantic-cache
  template:
    metadata:
      labels:
        app.kubernetes.io/name: semantic-cache
    spec:
      containers:
        - name: proxy
          image: python:3.11-slim
          env:
            - name: UPSTREAM_URL
              value: "http://vllm-engine.serving.svc.cluster.local:8000"
            - name: PORT
              value: "4001"
          command:
            - sh
            - -c
            - |
              pip install --no-cache-dir fastapi uvicorn httpx prometheus_client
              python3 /app/proxy.py
          ports:
            - name: http
              containerPort: 4001
          volumeMounts:
            - name: src
              mountPath: /app/proxy.py
              subPath: proxy.py
          readinessProbe:
            httpGet:
              path: /health
              port: 4001
            initialDelaySeconds: 5
            periodSeconds: 5
          resources:
            requests:
              cpu: "100m"
              memory: "128Mi"
            limits:
              cpu: "500m"
              memory: "256Mi"
      volumes:
        - name: src
          configMap:
            name: semantic-cache-src
---
apiVersion: v1
kind: Service
metadata:
  name: semantic-cache
  namespace: serving
  labels:
    app.kubernetes.io/name: semantic-cache
spec:
  type: ClusterIP
  ports:
    - name: http
      port: 4001
      targetPort: 4001
  selector:
    app.kubernetes.io/name: semantic-cache
EOF
fi

kubectl -n serving rollout status deployment/semantic-cache --timeout=240s

echo "=== 4. Port-Forwarding Services & Verifying Live /metrics ==="
kubectl -n telemetry port-forward svc/mock-dcgm-exporter "${DCGM_LOCAL_PORT}:9400" >"${TMP_DIR}/pf-dcgm.log" 2>&1 &
PF_PIDS+=("$!")
kubectl -n serving port-forward svc/vllm-engine "${VLLM_LOCAL_PORT}:8000" >"${TMP_DIR}/pf-vllm.log" 2>&1 &
PF_PIDS+=("$!")
kubectl -n serving port-forward svc/semantic-cache "${CACHE_LOCAL_PORT}:4001" >"${TMP_DIR}/pf-cache.log" 2>&1 &
PF_PIDS+=("$!")

wait_for_http "http://127.0.0.1:${DCGM_LOCAL_PORT}/healthz" 30
wait_for_http "http://127.0.0.1:${VLLM_LOCAL_PORT}/health" 30
wait_for_http "http://127.0.0.1:${CACHE_LOCAL_PORT}/health" 30

curl -fsS "http://127.0.0.1:${DCGM_LOCAL_PORT}/metrics" | grep -q "DCGM_FI_DEV_GPU_UTIL"
curl -fsS "http://127.0.0.1:${DCGM_LOCAL_PORT}/metrics" | grep -q "DCGM_FI_DEV_FB_USED"
echo "[OK] mock-dcgm /metrics verified."

curl -fsS "http://127.0.0.1:${VLLM_LOCAL_PORT}/metrics" | grep -q "vllm:kv_cache_usage_perc"
echo "[OK] mock-vllm /metrics verified."

echo "=== 5. Verifying Live Semantic Cache -> Mock vLLM Path ==="
PAYLOAD='{"model":"llama-3.1-8b-instruct","messages":[{"role":"user","content":"Explain PagedAttention KV-cache block allocation."}],"stream":false}'
MISS_HDRS="$(curl -fsS -D - -o /dev/null -X POST "http://127.0.0.1:${CACHE_LOCAL_PORT}/v1/chat/completions" -H "Content-Type: application/json" -d "${PAYLOAD}")"
echo "${MISS_HDRS}" | grep -iq "x-cache-status: MISS"
HIT_HDRS="$(curl -fsS -D - -o /dev/null -X POST "http://127.0.0.1:${CACHE_LOCAL_PORT}/v1/chat/completions" -H "Content-Type: application/json" -d "${PAYLOAD}")"
echo "${HIT_HDRS}" | grep -iq "x-cache-status: HIT-EXACT"
curl -fsS "http://127.0.0.1:${CACHE_LOCAL_PORT}/metrics" | grep -q "llm_cache_hits_total"
echo "[OK] semantic-cache MISS -> HIT-EXACT & /metrics verified."

echo "=== 6. Running bench_runner.py Against Port-Forwarded Mock vLLM ==="
uv run --no-project --with httpx python3 "${ROOT_DIR}/02-llm-serving-stack/benchmarks/bench_runner.py" \
  --url "http://127.0.0.1:${VLLM_LOCAL_PORT}" \
  --concurrency 4 \
  --requests 12 \
  --max-tokens 16 \
  --out "${TMP_DIR}/bench_report.json"

python3 - "${TMP_DIR}/bench_report.json" <<'PY'
import json
import sys

report = json.loads(open(sys.argv[1], encoding="utf-8").read())
assert report["successful"] == 12, f"Expected 12 successful requests, got {report}"
assert report["failed"] == 0, f"Expected 0 failed requests, got {report}"
print(f"[OK] Benchmark summary: successful={report['successful']}, goodput={report['goodput_slo_pct']}%, p50_ttft_ms={report['ttft_ms']['p50']}")
PY

curl -fsS "http://127.0.0.1:${VLLM_LOCAL_PORT}/metrics" | grep -q "vllm:request_success_total"
echo "[OK] End-to-end Kind smoke verification passed."
