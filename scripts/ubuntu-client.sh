#!/usr/bin/env bash
set -xeuo pipefail

# Installs kubectl and helm, and fetches the admin kubeconfig from a control plane.

# Change Me
KUBERNETES_CONTROL_PLANE_HOST="${KUBERNETES_CONTROL_PLANE_HOST:-}" # ex) "kubernetes-control-plane-1.lan"
: "${KUBERNETES_CONTROL_PLANE_HOST:?Change Me: set this at the top of the script}"

# Optional
KUBERNETES_CONTROL_PLANE_USER="${KUBERNETES_CONTROL_PLANE_USER:-root}"
KUBERNETES_KUBECTL_VERSION="${KUBERNETES_KUBECTL_VERSION:-v1.31.14}"

KUBE_DIR="${HOME}/.kube"
KUBE_CONFIG="${KUBE_DIR}/config"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

if ! command -v kubectl >/dev/null 2>&1; then
  echo "[INFO] kubectl not found, installing ${KUBERNETES_KUBECTL_VERSION}..."
  curl -fsSLo "${tmp_dir}/kubectl" "https://dl.k8s.io/release/${KUBERNETES_KUBECTL_VERSION}/bin/linux/amd64/kubectl"
  chmod +x "${tmp_dir}/kubectl"
  sudo install -m 755 "${tmp_dir}/kubectl" /usr/local/bin/kubectl
else
  echo "[INFO] kubectl already installed, skipping."
fi

if ! getent ahosts "${KUBERNETES_CONTROL_PLANE_HOST}" >/dev/null 2>&1; then
  echo "[ERROR] ${KUBERNETES_CONTROL_PLANE_HOST} not resolvable, exiting..." >&2
  exit 1
fi

mkdir -p "${KUBE_DIR}"
scp "${KUBERNETES_CONTROL_PLANE_USER}@${KUBERNETES_CONTROL_PLANE_HOST}:/etc/kubernetes/admin.conf" "${KUBE_CONFIG}"
chmod 600 "${KUBE_CONFIG}"

echo "[INFO] Verifying cluster access..."
kubectl get nodes

curl -fsSLo "${tmp_dir}/get_helm.sh" https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3
chmod +x "${tmp_dir}/get_helm.sh"
"${tmp_dir}/get_helm.sh"
exit 0
