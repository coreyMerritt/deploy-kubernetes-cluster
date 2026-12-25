#!/usr/bin/env bash
set -xeuo pipefail

# Joins this machine as a worker node to an EXISTING cluster.
# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

KUBERNETES_WORKER_HOSTNAME="${KUBERNETES_WORKER_HOSTNAME:-kubernetes-gpu-worker-1}"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-kubernetes-control-plane-1.lan:6443}"
KUBELET_MARKER="/etc/kubernetes/kubelet.conf"

usage() {
  cat >&2 <<'EOF'
Usage: sudo env KUBERNETES_TOKEN="<token>" KUBERNETES_CERT_HASH="<hash>" \
  ./scripts/rocky-join-worker.sh

Optional: KUBERNETES_WORKER_HOSTNAME (default kubernetes-gpu-worker-1),
          KUBERNETES_CONTROL_PLANE_ENDPOINT (default kubernetes-control-plane-1.lan:6443)

Generate the token and hash on a control plane (see README.md):
  kubeadm token create --print-join-command
EOF
}

require_root

already_joined=false
if [[ -f "$KUBELET_MARKER" ]]; then
  already_joined=true
  echo "[INFO] Found $KUBELET_MARKER, this node has already joined a cluster. Skipping kubeadm join."
  # Renaming a joined node breaks it, so keep the current hostname
  KUBERNETES_WORKER_HOSTNAME="$(uname -n)"
else
  # Join credentials are secrets: keep them out of xtrace
  set +x
  missing=()
  [[ -n "${KUBERNETES_TOKEN:-}" ]] || missing+=(KUBERNETES_TOKEN)
  [[ -n "${KUBERNETES_CERT_HASH:-}" ]] || missing+=(KUBERNETES_CERT_HASH)
  set -x
  if (( ${#missing[@]} > 0 )); then
    echo "[ERROR] Missing required variable(s): ${missing[*]}" >&2
    usage
    exit 1
  fi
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
