#!/usr/bin/env bash
set -xeuo pipefail

KUBERNETES_CONTROL_PLANE_USER="${KUBERNETES_CONTROL_PLANE_USER:-root}"
KUBERNETES_CONTROL_PLANE_HOST="${KUBERNETES_CONTROL_PLANE_HOST:-kubernetes-control-plane-1.lan}"
KUBERNETES_KUBECTL_VERSION="${KUBERNETES_KUBECTL_VERSION:-v1.31.14}"
KUBE_DIR="${HOME}/.kube"
KUBE_CONFIG="${KUBE_DIR}/config"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

# Install kubectl
if ! command -v kubectl >/dev/null 2>&1; then
  echo "[INFO] kubectl not found, installing ${KUBERNETES_KUBECTL_VERSION}..."
  curl -fsSLo "${tmp_dir}/kubectl" "https://dl.k8s.io/release/${KUBERNETES_KUBECTL_VERSION}/bin/linux/amd64/kubectl"
  chmod +x "${tmp_dir}/kubectl"
  sudo install -m 755 "${tmp_dir}/kubectl" /usr/local/bin/kubectl
else
  echo "[INFO] kubectl already installed, skipping."
fi

# Fail early if the control plane hostname does not resolve (add it to DNS or /etc/hosts)
if ! getent ahosts "${KUBERNETES_CONTROL_PLANE_HOST}" >/dev/null 2>&1; then
  echo "[ERROR] ${KUBERNETES_CONTROL_PLANE_HOST} not resolvable, exiting..." >&2
  exit 1
fi

# Pull admin kubeconfig from control plane
mkdir -p "${KUBE_DIR}"
scp "${KUBERNETES_CONTROL_PLANE_USER}@${KUBERNETES_CONTROL_PLANE_HOST}:/etc/kubernetes/admin.conf" "${KUBE_CONFIG}"
chmod 600 "${KUBE_CONFIG}"

# Verify access
echo "[INFO] Verifying cluster access..."
kubectl get nodes

# Install helm
curl -fsSLo "${tmp_dir}/get_helm.sh" https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3
chmod +x "${tmp_dir}/get_helm.sh"
"${tmp_dir}/get_helm.sh"
exit 0
