# NGINX Gateway Fabric Installation Suite

[![test](https://github.com/Abdelrhman2371999/NGINX-Plus-Gateway-Fabric-Installation-Suite/actions/workflows/test.yml/badge.svg)](https://github.com/Abdelrhman2371999/NGINX-Plus-Gateway-Fabric-Installation-Suite/actions/workflows/test.yml)

Install NGINX Gateway Fabric (NGF) 2.9.2 on Kubernetes with NGINX Plus or NGINX Open Source, try it with a working demo, and move to it from an Ingress controller.

Maintained by Abdelrhman Hamed Mousaa.

## How it works

```mermaid
flowchart LR
  C[Client] --> LB[Load balancer<br/>MetalLB, F5 BIG-IP or cloud]
  LB --> DP[NGINX data plane<br/>one Deployment per Gateway]
  DP --> A[coffee-stable 90%]
  DP --> B[coffee-canary 10%]
  DP --> T[tea, rate limited]
  CP[NGF control plane] -->|config over gRPC| DP
  K[Gateway, HTTPRoute, policies] --> CP
```

You write Gateway API resources. The control plane turns them into NGINX configuration and creates a Deployment and a Service for each Gateway, named `<gateway>-nginx`.

## Quick start

You need Kubernetes 1.32 or later, `kubectl`, `helm` 3, `openssl`, and a way to provide `LoadBalancer` addresses. On bare metal, see [MetalLB](docs/kubernetes-cluster.md#load-balancer-addresses-with-metallb).

```bash
# 1. Install, choosing one
./install.sh oss
./install.sh plus /path/to/license.jwt

# 2. Self-signed certificate for the demo
kubectl apply -f examples/demo/namespace.yaml
openssl req -x509 -nodes -days 365 -newkey rsa:2048 -keyout tls.key -out tls.crt \
  -subj "/CN=app-test.example.com" -addext "subjectAltName=DNS:app-test.example.com"
kubectl -n demo create secret tls app-test-tls --key tls.key --cert tls.crt

# 3. Demo
kubectl apply -k examples/demo

# 4. Test
kubectl -n demo get gateway gateway      # shows the address
./test.sh <address>
```

If Git did not keep the scripts executable, run them with `bash install.sh` and `bash test.sh`.

No load balancer? Use NodePort, then pass the IP of the node that runs the data-plane pod:

```bash
./install.sh oss -f helm/values-nodeport.yaml
./test.sh <node-ip> 30080 30443
```

## What the demo shows

| Feature | File |
|---|---|
| TLS termination and HTTPS redirect | `gateway.yaml`, `routes.yaml` |
| Canary release, 90/10 | `routes.yaml` |
| Response headers | `routes.yaml` |
| Rate limit per client IP, 429 when exceeded | `rate-limit.yaml` |

## Guides

- [Kubernetes cluster and MetalLB](docs/kubernetes-cluster.md)
- [Moving from an Ingress controller](docs/migration.md), with a checklist and notes for F5 BIG-IP
- [Metrics, dashboards and Dynatrace](docs/observability.md)
- [Troubleshooting](docs/troubleshooting.md), from a real lab investigation
- [NGINX Plus on Ubuntu](docs/nginx-plus-on-ubuntu.md), without Kubernetes

## What is tested

CI installs NGF with NGINX Open Source on a kind cluster, deploys the demo and runs `test.sh`. The NGINX Plus path needs a license, so CI does not cover it. Test it in your own environment before relying on it.

## Uninstall

```bash
kubectl delete -k examples/demo
helm uninstall ngf -n nginx-gateway
kubectl delete namespace nginx-gateway
```

CRDs are left in place on purpose: deleting them deletes every Gateway and HTTPRoute in the cluster.

## References

- [NGINX Gateway Fabric documentation](https://docs.nginx.com/nginx-gateway-fabric/)
- [Gateway API](https://gateway-api.sigs.k8s.io/)
