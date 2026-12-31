# Kubernetes cluster and MetalLB

Notes for a small Ubuntu lab cluster: one control-plane node and two workers. NGF 2.9.2 needs Kubernetes 1.32 or later.

## Prepare every node

- 2 vCPUs, 2 GB RAM and 20 GB disk at least; a unique hostname and a static IP
- Swap off: `sudo swapoff -a`, and comment it out in `/etc/fstab`
- containerd installed with `SystemdCgroup = true`
- kubeadm, kubelet and kubectl installed from the [official packages](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/)

Ports to open between nodes:

| Port | Where | For |
|---|---|---|
| 6443/tcp | control plane | Kubernetes API |
| 2379-2380/tcp | control plane | etcd |
| 10250/tcp | all | kubelet |
| 10257, 10259/tcp | control plane | controller manager, scheduler |
| 30000-32767/tcp | all | NodePort Services |
| 7946/tcp and udp | all | MetalLB |

Your CNI needs its own ports too.

## Create the cluster

```bash
# Control plane. Pick a pod range that does not overlap your node network.
sudo kubeadm init --pod-network-cidr=10.244.0.0/16
mkdir -p ~/.kube
sudo cp /etc/kubernetes/admin.conf ~/.kube/config
sudo chown "$(id -u):$(id -g)" ~/.kube/config

# Install a CNI such as Calico, then print the command to run on each worker
kubeadm token create --print-join-command

kubectl get nodes    # all should become Ready
```

## Load balancer addresses with MetalLB

Bare-metal clusters have nothing that hands out `LoadBalancer` addresses. MetalLB does it on your own network.

```bash
kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.16.2/config/manifests/metallb-native.yaml
kubectl -n metallb-system wait --for=condition=ready pod -l app=metallb --timeout=120s

# Edit the address range first
kubectl apply -f examples/metallb/ip-pool.yaml
```
