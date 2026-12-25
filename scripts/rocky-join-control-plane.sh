#!/usr/bin/env bash
set -xeuo pipefail

# Adds this machine as an additional control plane node to an EXISTING cluster.

# Join credentials are secrets: xtrace stays off until the checks pass
set +x
# ━━━━━━━━━━━━━━ CHANGE ME ━━━━━━━━━━━━━━
# Fill these in here, or pass them as environment variables. The script exits if any is empty.
KUBERNETES_CONTROL_PLANE_HOSTNAME="${KUBERNETES_CONTROL_PLANE_HOSTNAME:-}" # Change Me: this machine's new, unique hostname, ex) "kubernetes-control-plane-2"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-}" # Change Me: host:port of the existing cluster's endpoint, ex) "kubernetes-control-plane-1.lan:6443"
# Generate the next four on an existing control plane, as root:
#   kubeadm token create --print-join-command --certificate-key "$(kubeadm init phase upload-certs --upload-certs | tail -n 1)"
# From the printed `kubeadm join <endpoint>` line: --token is KUBERNETES_TOKEN, --discovery-token-ca-cert-hash is KUBERNETES_CERT_HASH,
# and --certificate-key is KUBERNETES_CERTIFICATE_KEY. The endpoint in that line is KUBERNETES_CONTROL_PLANE_ENDPOINT.
KUBERNETES_TOKEN="${KUBERNETES_TOKEN:-}" # Change Me: join token (--token), ex) "abcdef.0123456789abcdef"
KUBERNETES_CERT_HASH="${KUBERNETES_CERT_HASH:-}" # Change Me: CA cert hash (--discovery-token-ca-cert-hash), ex) "sha256:<64 hex chars>". The sha256: prefix is optional.
KUBERNETES_CERTIFICATE_KEY="${KUBERNETES_CERTIFICATE_KEY:-}" # Change Me: certificate key (--certificate-key), ex) "<64 hex chars>"
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
: "${KUBERNETES_CONTROL_PLANE_HOSTNAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_ENDPOINT:?Change Me: set this at the top of the script}"
: "${KUBERNETES_TOKEN:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERT_HASH:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CERTIFICATE_KEY:?Change Me: set this at the top of the script}"
set -x

# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

# ━━━━━━━━━━━━━━ OPTIONAL ━━━━━━━━━━━━━━
KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}" # Kubernetes minor version to install
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# ━━━━━━━━━━━━━━ CONSTANTS ━━━━━━━━━━━━━━
KUBEADM_MARKER="/etc/kubernetes/admin.conf"
ETCD_MANIFEST="/etc/kubernetes/manifests/etcd.yaml"
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

require_root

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
