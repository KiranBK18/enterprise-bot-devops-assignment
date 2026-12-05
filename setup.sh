#!/usr/bin/env bash
set -euo pipefail

CLUSTER_NAME="demo"
NAMESPACE="demo"
RELEASE_NAME="demo"
IMAGE_REPO="demo-service"
IMAGE_TAG="0.1.0"
FULL_IMAGE="${IMAGE_REPO}:${IMAGE_TAG}"
INGRESS_NGINX_MANIFEST="https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.3/deploy/static/provider/kind/deploy.yaml"

cd "$(dirname "$0")"

echo "==> [1/4] Checking kind cluster '${CLUSTER_NAME}'"
if kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  echo "    Cluster '${CLUSTER_NAME}' already exists — reusing."
else
  echo "    Creating kind cluster '${CLUSTER_NAME}' with ingress port mappings..."
  cat << 'KINDCFG' | kind create cluster --name "${CLUSTER_NAME}" --config=-
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4
nodes:
  - role: control-plane
    kubeadmConfigPatches:
      - |
        kind: InitConfiguration
        nodeRegistration:
          kubeletExtraArgs:
            node-labels: "ingress-ready=true"
    extraPortMappings:
      - containerPort: 80
        hostPort: 80
        protocol: TCP
      - containerPort: 443
        hostPort: 443
        protocol: TCP
KINDCFG
fi

kubectl config use-context "kind-${CLUSTER_NAME}" >/dev/null

echo "==> [2/4] Installing / updating ingress-nginx controller"
kubectl apply -f "${INGRESS_NGINX_MANIFEST}"

echo "    Waiting for ingress-nginx controller to be ready..."
kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s

echo "==> [3/4] Building and loading Docker image '${FULL_IMAGE}' into kind"
docker build -t "${FULL_IMAGE}" ./service
kind load docker-image "${FULL_IMAGE}" --name "${CLUSTER_NAME}"

echo "==> [4/4] Deploying Helm release '${RELEASE_NAME}' into namespace '${NAMESPACE}'"
helm upgrade --install "${RELEASE_NAME}" ./chart \
  --namespace "${NAMESPACE}" \
  --create-namespace \
  --set image.repository="${IMAGE_REPO}" \
  --set image.tag="${IMAGE_TAG}" \
  --wait \
  --timeout 120s

echo ""
echo "Setup complete! Verify with:"
echo "  curl --resolve demo.local:80:127.0.0.1 http://demo.local/"
echo "  curl --resolve demo.local:80:127.0.0.1 http://demo.local/healthz"
