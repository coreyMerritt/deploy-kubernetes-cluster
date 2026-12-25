#!/usr/bin/env bash
set -xeuo pipefail

# Adds this machine as an additional control plane node to an EXISTING cluster.
# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

KUBERNETES_CONTROL_PLANE_HOSTNAME="${KUBERNETES_CONTROL_PLANE_HOSTNAME:-}"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-kubernetes-control-plane-1.lan:6443}"
KUBEADM_MARKER="/etc/kubernetes/admin.conf"
ETCD_MANIFEST="/etc/kubernetes/manifests/etcd.yaml"

usage() {
  cat >&2 <<'EOF'
Usage: sudo env KUBERNETES_CONTROL_PLANE_HOSTNAME="<this-node-name>" KUBERNETES_TOKEN="<token>" \
  KUBERNETES_CERT_HASH="<hash>" KUBERNETES_CERTIFICATE_KEY="<certificate-key>" \
  ./scripts/rocky-join-control-plane.sh

Optional: KUBERNETES_CONTROL_PLANE_ENDPOINT (default kubernetes-control-plane-1.lan:6443)

Generate the token, hash and certificate key on an existing control plane (see README.md):
  kubeadm token create --print-join-command --certificate-key "$(kubeadm init phase upload-certs --upload-certs | tail -n 1)"
EOF
}

fail_missing() {
  echo "[ERROR] Missing required variable(s): $*" >&2
  usage
  exit 1
}

require_root

if [[ -z "$KUBERNETES_CONTROL_PLANE_HOSTNAME" ]]; then
  fail_missing KUBERNETES_CONTROL_PLANE_HOSTNAME
fi

endpoint_host="${KUBERNETES_CONTROL_PLANE_ENDPOINT%:*}"
if ! getent ahosts "$endpoint_host" >/dev/null; then
  echo "[ERROR] Endpoint host ${endpoint_host} does not resolve. Fix DNS or /etc/hosts first." >&2
  exit 1
fi

already_joined=false
if [[ -f "$KUBEADM_MARKER" ]]; then
  # kubeadm writes admin.conf early, so a join that failed partway leaves it behind without an etcd member
  if [[ ! -f "$ETCD_MANIFEST" ]]; then
    echo "[ERROR] Found $KUBEADM_MARKER but no $ETCD_MANIFEST: an earlier join did not finish. Run 'kubeadm reset -f', then re-run this script with new credentials." >&2
    exit 1
  fi
  already_joined=true
  echo "[INFO] Found $KUBEADM_MARKER, this node is already in a cluster. Skipping kubeadm join."
else
  # Join credentials are secrets: keep them out of xtrace
  set +x
  missing=()
  [[ -n "${KUBERNETES_TOKEN:-}" ]] || missing+=(KUBERNETES_TOKEN)
  [[ -n "${KUBERNETES_CERT_HASH:-}" ]] || missing+=(KUBERNETES_CERT_HASH)
  [[ -n "${KUBERNETES_CERTIFICATE_KEY:-}" ]] || missing+=(KUBERNETES_CERTIFICATE_KEY)
  set -x
  if (( ${#missing[@]} > 0 )); then
    fail_missing "${missing[@]}"
  fi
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
