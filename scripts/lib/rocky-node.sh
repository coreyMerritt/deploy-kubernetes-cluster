#!/usr/bin/env bash
# Shared functions for Rocky Linux Kubernetes nodes. Sourced by the rocky-*.sh entry points.
set -xeuo pipefail

KUBERNETES_MINOR_VERSION="${KUBERNETES_MINOR_VERSION:-v1.31}"

require_root() {
  if [[ "$EUID" -ne 0 ]]; then
    echo "[ERROR] This script must be run as root." >&2
    exit 1
  fi
}

set_node_hostname() {
  # Renaming a joined node breaks it, so once kubelet.conf exists (every joined node, control planes included) keep the current hostname
  if [[ -f /etc/kubernetes/kubelet.conf ]]; then
    echo "[INFO] This node already joined a cluster, keeping hostname $(uname -n)."
    return 0
  fi
  hostnamectl set-hostname "$1"
}

force_dnf_ipv4() {
  if ! grep -qs '^ip_resolve=' /etc/dnf/dnf.conf; then
    echo "ip_resolve=4" >> /etc/dnf/dnf.conf
  fi
  dnf clean metadata
}

install_base_packages() {
  dnf update -y
  dnf install -y dnf-plugins-core
  dnf config-manager --add-repo https://download.docker.com/linux/rhel/docker-ce.repo
  dnf install -y \
    tar \
    containerd.io \
    conntrack-tools \
    openssl \
    curl \
    iscsi-initiator-utils
}

enable_iscsid() {
  systemctl enable --now iscsid
}

disable_swap() {
  # Kubernetes requires swap to be off
  swapoff -a
  sed -i '/swap/d' /etc/fstab
}

load_kernel_modules() {
  cat <<EOF | tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF
  modprobe overlay
  modprobe br_netfilter
}

set_sysctl_params() {
  cat <<EOF | tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables  = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward                 = 1
EOF
  sysctl --system
}

disable_firewalld() {
  if systemctl cat firewalld.service >/dev/null 2>&1; then
    systemctl disable --now firewalld
  fi
}

install_containerd() {
  mkdir -p /etc/containerd
  containerd config default | tee /etc/containerd/config.toml
  sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
  systemctl enable containerd
  systemctl restart containerd
}

install_kubernetes_packages() {
  cat <<EOF | tee /etc/yum.repos.d/kubernetes.repo
[kubernetes]
name=Kubernetes
baseurl=https://pkgs.k8s.io/core:/stable:/${KUBERNETES_MINOR_VERSION}/rpm/
enabled=1
gpgcheck=1
gpgkey=https://pkgs.k8s.io/core:/stable:/${KUBERNETES_MINOR_VERSION}/rpm/repodata/repomd.xml.key
exclude=kubelet kubeadm kubectl cri-tools kubernetes-cni
EOF
  dnf install -y kubelet kubeadm kubectl --disableexcludes=kubernetes
  systemctl enable --now kubelet
}

# Usage: prepare_node <hostname>
prepare_node() {
  local hostname
  hostname="${1:?prepare_node needs a hostname}"
  set_node_hostname "$hostname"
  force_dnf_ipv4
  install_base_packages
  enable_iscsid
  disable_swap
  load_kernel_modules
  set_sysctl_params
  disable_firewalld
  install_containerd
  install_kubernetes_packages
}

configure_kubectl_access() {
  local user home group
  user="${SUDO_USER:-$(id -un)}"
  home="$(getent passwd "$user" | cut -d: -f6)"
  group="$(id -gn "$user")"
  install -d -o "$user" -g "$group" "${home}/.kube"
  mkdir -p /root/.kube
  install -m 600 -o "$user" -g "$group" /etc/kubernetes/admin.conf "${home}/.kube/config"
  install -m 600 /etc/kubernetes/admin.conf /root/.kube/config
}

# Usage: wait_for_node_ready <hostname>
wait_for_node_ready() {
  kubectl --kubeconfig /etc/kubernetes/admin.conf wait --for=condition=Ready "node/$1" --timeout=300s
  kubectl --kubeconfig /etc/kubernetes/admin.conf get nodes
}
