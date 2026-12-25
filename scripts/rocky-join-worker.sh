#!/usr/bin/env bash
set -xeuo pipefail

# Joins this machine as a worker to an EXISTING cluster.

# xtrace off for secrets
set +x
# Change Me
KUBERNETES_WORKER_HOSTNAME="${KUBERNETES_WORKER_HOSTNAME:-}" # ex) "kubernetes-gpu-worker-1"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-}" # ex) "kubernetes-control-plane-1.lan:6443"
KUBERNETES_TOKEN="${KUBERNETES_TOKEN:-}" # ex) "abcdef.0123456789abcdef"
KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH:-}" # ex) "sha256:<64 hex chars>"
: "${KUBERNETES_WORKER_HOSTNAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_ENDPOINT:?Change Me: set this at the top of the script}"
: "${KUBERNETES_TOKEN:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERT_HASH:?Change Me: set this at the top of the script}"
set -x

# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

# Optional
KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}"

KUBELET_MARKER="/etc/kubernetes/kubelet.conf"

require_root

already_joined=false
if [[ -f "$KUBELET_MARKER" ]]; then
  already_joined=true
  echo "[INFO] Found $KUBELET_MARKER, this node has already joined a cluster. Skipping kubeadm join."
fi

endpoint_host="${KUBERNETES_CONTROL_PLANE_ENDPOINT%:*}"
if ! getent ahosts "$endpoint_host" >/dev/null; then
  echo "[ERROR] Endpoint host ${endpoint_host} does not resolve. Fix DNS or /etc/hosts first." >&2
  exit 1
fi

prepare_node "$KUBERNETES_WORKER_HOSTNAME"
dnf install -y nfs-utils

if [[ "$already_joined" == false ]]; then
  set +x
  KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH#sha256:}"
  kubeadm join "$KUBERNETES_CONTROL_PLANE_ENDPOINT" \
    --token "$KUBERNETES_TOKEN" \
    --discovery-token-ca-cert-hash "sha256:${KUBERNETES_CERT_HASH}"
  set -x
fi

exit 0
