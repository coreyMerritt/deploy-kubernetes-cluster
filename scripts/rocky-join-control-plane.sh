#!/usr/bin/env bash
set -xeuo pipefail

# Adds this machine as a control plane to an EXISTING cluster.

# xtrace off for secrets
set +x
# Change Me
KUBERNETES_CONTROL_PLANE_HOSTNAME="${KUBERNETES_CONTROL_PLANE_HOSTNAME:-}" # ex) "kubernetes-control-plane-2"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-}" # ex) "kubernetes-control-plane-1.lan:6443"
KUBERNETES_TOKEN="${KUBERNETES_TOKEN:-}" # ex) "abcdef.0123456789abcdef"
KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH:-}" # ex) "sha256:<64 hex chars>"
KUBERNETES_CERTIFICATE_KEY="${KUBERNETES_CERTIFICATE_KEY:-}" # ex) "<64 hex chars>"
: "${KUBERNETES_CONTROL_PLANE_HOSTNAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_ENDPOINT:?Change Me: set this at the top of the script}"
: "${KUBERNETES_TOKEN:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERT_HASH:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERTIFICATE_KEY:?Change Me: set this at the top of the script}"
set -x

# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

# Optional
KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}"

KUBEADM_MARKER="/etc/kubernetes/admin.conf"
ETCD_MANIFEST="/etc/kubernetes/manifests/etcd.yaml"

require_root

endpoint_host="${KUBERNETES_CONTROL_PLANE_ENDPOINT%:*}"
if ! getent ahosts "$endpoint_host" >/dev/null; then
  echo "[ERROR] Endpoint host ${endpoint_host} does not resolve. Fix DNS or /etc/hosts first." >&2
  exit 1
fi

already_joined=false
if [[ -f "$KUBEADM_MARKER" ]]; then
  # Partial join leaves admin.conf
  if [[ ! -f "$ETCD_MANIFEST" ]]; then
    echo "[ERROR] Found $KUBEADM_MARKER but no $ETCD_MANIFEST: an earlier join did not finish. Run 'kubeadm reset -f', then re-run this script with new credentials." >&2
    exit 1
  fi
  already_joined=true
  echo "[INFO] Found $KUBEADM_MARKER, this node is already in a cluster. Skipping kubeadm join."
fi

prepare_node "$KUBERNETES_CONTROL_PLANE_HOSTNAME"

if [[ "$already_joined" == false ]]; then
  set +x
  KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH#sha256:}"
  kubeadm join "$KUBERNETES_CONTROL_PLANE_ENDPOINT" \
    --control-plane \
    --token "$KUBERNETES_TOKEN" \
    --discovery-token-ca-cert-hash "sha256:${KUBERNETES_CERT_HASH}" \
    --certificate-key "$KUBERNETES_CERTIFICATE_KEY"
  set -x
fi

configure_kubectl_access
wait_for_node_ready "$KUBERNETES_CONTROL_PLANE_HOSTNAME"
exit 0
