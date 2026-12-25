# deploy-kubernetes-cluster

kubeadm scripts for Rocky Linux Kubernetes nodes, plus a helper that sets up kubectl on an Ubuntu client.

| Script | Run on | Purpose |
| --- | --- | --- |
| `scripts/rocky-create-new-cluster.sh` | First control plane | Creates a NEW cluster (`kubeadm init`) and deploys flannel |
| `scripts/rocky-join-control-plane.sh` | New machine | Adds this machine as a control plane to an EXISTING cluster |
| `scripts/rocky-join-worker.sh` | New machine | Adds this machine as a worker to an existing cluster |
| `scripts/ubuntu-client.sh` | Ubuntu workstation | Installs kubectl and helm, fetches the admin kubeconfig |
| `scripts/lib/rocky-node.sh` | n/a | Shared functions, sourced by the Rocky scripts |

The Rocky scripts source `scripts/lib/rocky-node.sh`, so run them from a full checkout of this repository.

## Environment variables

| Variable | Used by | Default |
| --- | --- | --- |
| `KUBERNETES_MINOR_VERSION` | Rocky scripts | `v1.31` |
| `KUBERNETES_CONTROL_PLANE_HOSTNAME` | create, join-control-plane | create: `kubernetes-control-plane-1`; join-control-plane: required |
| `KUBERNETES_CONTROL_PLANE_DNS_NAME` | create | `kubernetes-control-plane-1.lan` |
| `KUBERNETES_CONTROL_PLANE_IP_ADDRESS` | create | `10.0.5.99` |
| `KUBERNETES_CONTROL_PLANE_ENDPOINT` | create, join-control-plane, join-worker | `kubernetes-control-plane-1.lan:6443` |
| `KUBERNETES_TOKEN` | join-control-plane, join-worker | required unless already joined |
| `KUBERNETES_CERT_HASH` | join-control-plane, join-worker | required unless already joined; the `sha256:` prefix is optional |
| `KUBERNETES_CERTIFICATE_KEY` | join-control-plane | required unless already joined |
| `KUBERNETES_WORKER_HOSTNAME` | join-worker | `kubernetes-gpu-worker-1` |
| `KUBERNETES_CONTROL_PLANE_USER` | ubuntu-client | `root` |
| `KUBERNETES_CONTROL_PLANE_HOST` | ubuntu-client | `kubernetes-control-plane-1.lan` |
| `KUBERNETES_KUBECTL_VERSION` | ubuntu-client | `v1.31.14` |

## Usage

Create a new cluster on the first control plane. The endpoint host must already resolve (DNS or `/etc/hosts`):

```bash
sudo ./scripts/rocky-create-new-cluster.sh
```

Add another control plane to an existing cluster:

```bash
sudo env \
  KUBERNETES_CONTROL_PLANE_HOSTNAME="kubernetes-control-plane-2" \
  KUBERNETES_TOKEN="<token>" \
  KUBERNETES_CERT_HASH="<hash>" \
  KUBERNETES_CERTIFICATE_KEY="<certificate-key>" \
  ./scripts/rocky-join-control-plane.sh
```

Add a worker to an existing cluster:

```bash
sudo env \
  KUBERNETES_WORKER_HOSTNAME="kubernetes-gpu-worker-1" \
  KUBERNETES_TOKEN="<token>" \
  KUBERNETES_CERT_HASH="<hash>" \
  ./scripts/rocky-join-worker.sh
```

Set up kubectl on an Ubuntu client:

```bash
./scripts/ubuntu-client.sh
```

## Generating join credentials

Run as root on an existing control plane. The certificate key expires after 2 hours and the token after 24 hours, so generate them right before joining.

Control plane:

```bash
kubeadm token create --print-join-command --certificate-key "$(kubeadm init phase upload-certs --upload-certs | tail -n 1)"
```

Worker:

```bash
kubeadm token create --print-join-command
```

The printed `kubeadm join` line maps to the variables as follows:

- `kubeadm join <host:port>` is `KUBERNETES_CONTROL_PLANE_ENDPOINT`
- `--token <token>` is `KUBERNETES_TOKEN`
- `--discovery-token-ca-cert-hash sha256:<hash>` is `KUBERNETES_CERT_HASH` (drop the `sha256:` prefix, or keep it; the scripts strip it)
- `--certificate-key <key>` is `KUBERNETES_CERTIFICATE_KEY` (control plane only)

## Clusters created before `--control-plane-endpoint` was set

kubeadm refuses control plane joins to clusters without a `controlPlaneEndpoint`. Run this once on the existing control plane:

```bash
(
  set -xeuo pipefail
  ENDPOINT="kubernetes-control-plane-1.lan:6443"
  config="$(kubectl -n kube-system get configmap kubeadm-config -o yaml)"
  if grep -q '^    controlPlaneEndpoint:' <<<"$config"; then
    echo "controlPlaneEndpoint already set, nothing to do"
  else
    sed "s/^    clusterName: .*/&\n    controlPlaneEndpoint: ${ENDPOINT}/" <<<"$config" | kubectl replace -f -
  fi
)
```

The endpoint host must be in the API server certificate's SANs. The default DNS name already is. For any other name, the certificate has to be regenerated with that name included.

## Notes

- If a control plane join fails partway, run `kubeadm reset -f` on that machine before retrying. A dead etcd member may also need removing from the cluster.
- etcd needs 3 control planes to survive losing one.
- An endpoint that points at a single node is still a single point of failure. Prefer a load balancer or VIP DNS name, chosen before cluster creation.
