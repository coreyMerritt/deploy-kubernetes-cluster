#!/usr/bin/env bash
set -xeuo pipefail

# Joins this machine as a worker node to an EXISTING cluster.

# Join credentials are secrets: xtrace stays off until the checks pass
set +x
# ━━━━━━━━━━━━━━ CHANGE ME ━━━━━━━━━━━━━━
# Fill these in here, or pass them as environment variables. The script exits if any is empty.
KUBERNETES_WORKER_HOSTNAME="${KUBERNETES_WORKER_HOSTNAME:-}" # Change Me: this machine's hostname, ex) "kubernetes-gpu-worker-1"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-}" # Change Me: host:port of the existing cluster's endpoint, ex) "kubernetes-control-plane-1.lan:6443"
# Generate the next two on a control plane, as root:
#   kubeadm token create --print-join-command
# From the printed `kubeadm join <endpoint>` line: --token is KUBERNETES_TOKEN and --discovery-token-ca-cert-hash is KUBERNETES_CERT_HASH.
KUBERNETES_TOKEN="${KUBERNETES_TOKEN:-}" # Change Me: join token (--token), ex) "abcdef.0123456789abcdef"
KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH:-}" # Change Me: CA cert hash (--discovery-token-ca-cert-hash), ex) "sha256:<64 hex chars>". The sha256: prefix is optional.
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
: "${KUBERNETES_WORKER_HOSTNAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_ENDPOINT:?Change Me: set this at the top of the script}"
: "${KUBERNETES_TOKEN:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERT_HASH:?Change Me: set this at the top of the script}"
set -x

# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

# ━━━━━━━━━━━━━━ OPTIONAL ━━━━━━━━━━━━━━
KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}" # Kubernetes minor version to install
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# ━━━━━━━━━━━━━━ CONSTANTS ━━━━━━━━━━━━━━
KUBELET_MARKER="/etc/kubernetes/kubelet.conf"
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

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
