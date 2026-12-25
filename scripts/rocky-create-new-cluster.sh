#!/usr/bin/env bash
set -xeuo pipefail

# Creates a NEW cluster on this machine (kubeadm init). To add a control plane to an existing cluster, use rocky-join-control-plane.sh.

# ━━━━━━━━━━━━━━ CHANGE ME ━━━━━━━━━━━━━━
# Fill these in here, or pass them as environment variables. The script exits if any is empty.
KUBERNETES_CONTROL_PLANE_HOSTNAME="${KUBERNETES_CONTROL_PLANE_HOSTNAME:-}" # Change Me: hostname for this machine, ex) "kubernetes-control-plane-1"
KUBERNETES_CONTROL_PLANE_DNS_NAME="${KUBERNETES_CONTROL_PLANE_DNS_NAME:-}" # Change Me: DNS name of this machine, added to the API server certificate, ex) "kubernetes-control-plane-1.lan"
KUBERNETES_CONTROL_PLANE_IP_ADDRESS="${KUBERNETES_CONTROL_PLANE_IP_ADDRESS:-}" # Change Me: IP of this machine, added to the API server certificate, ex) "10.0.5.99"
KUBERNETES_CONTROL_PLANE_ENDPOINT="${KUBERNETES_CONTROL_PLANE_ENDPOINT:-}" # Change Me: host:port other nodes join through, ex) "kubernetes-control-plane-1.lan:6443". Hard to change later, so prefer a VIP or load balancer name. The host must resolve before running.
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
: "${KUBERNETES_CONTROL_PLANE_HOSTNAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_DNS_NAME:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_IP_ADDRESS:?Change Me: set this at the top of the script}"
: "${KUBERNETES_CONTROL_PLANE_ENDPOINT:?Change Me: set this at the top of the script}"

# shellcheck source-path=SCRIPTDIR source=lib/rocky-node.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/rocky-node.sh"

# ━━━━━━━━━━━━━━ OPTIONAL ━━━━━━━━━━━━━━
KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}" # Kubernetes minor version to install
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# ━━━━━━━━━━━━━━ CONSTANTS ━━━━━━━━━━━━━━
# Must match the default Network in flannel's manifest
POD_CIDR="10.244.0.0/16"
KUBEADM_MARKER="/etc/kubernetes/admin.conf"
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

require_root

# kubeadm init fails partway if the endpoint does not resolve, so check before changing anything
endpoint_host="${KUBERNETES_CONTROL_PLANE_ENDPOINT%:*}"
if ! getent ahosts "$endpoint_host" >/dev/null; then
  echo "[ERROR] Endpoint host ${endpoint_host} does not resolve. Fix DNS or /etc/hosts first." >&2
  exit 1
fi

prepare_node "$KUBERNETES_CONTROL_PLANE_HOSTNAME"

if [[ -f "$KUBEADM_MARKER" ]]; then
  echo "[INFO] Kubernetes control plane already initialized (found $KUBEADM_MARKER). Skipping kubeadm init."
else
  echo "[INFO] No existing cluster found. Running kubeadm init..."
  kubeadm init \
    --pod-network-cidr "$POD_CIDR" \
    --control-plane-endpoint "$KUBERNETES_CONTROL_PLANE_ENDPOINT" \
    --upload-certs \
    --apiserver-cert-extra-sans "${KUBERNETES_CONTROL_PLANE_DNS_NAME},${KUBERNETES_CONTROL_PLANE_HOSTNAME},${KUBERNETES_CONTROL_PLANE_IP_ADDRESS}"
fi

configure_kubectl_access

kubectl --kubeconfig /etc/kubernetes/admin.conf apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml
kubectl --kubeconfig /etc/kubernetes/admin.conf rollout status daemonset/kube-flannel-ds -n kube-flannel --timeout=300s
wait_for_node_ready "$KUBERNETES_CONTROL_PLANE_HOSTNAME"

echo "[INFO] Cluster created. Generate join credentials for more nodes as shown in README.md."
exit 0
