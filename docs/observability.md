# Metrics, dashboards and Dynatrace

## Prometheus and Grafana

The control plane and every data-plane pod serve Prometheus metrics on port 9113, and carry the usual `prometheus.io/*` annotations.

```bash
kubectl -n demo port-forward deployment/gateway-nginx 9113
curl -s http://localhost:9113/metrics | head
```

With kube-prometheus-stack, turn on the ServiceMonitor for the control plane:

```bash
./install.sh oss --set nginxGateway.metrics.serviceMonitor.enable=true
```

Your Prometheus may only select ServiceMonitors with certain labels; add them under `nginxGateway.metrics.serviceMonitor.labels`.

## NGINX Plus dashboard

With NGINX Plus, the data plane serves the live dashboard on port 8765. By default only localhost may read it, so use a port-forward:

```bash
kubectl -n demo port-forward deployment/gateway-nginx 8765
# open http://localhost:8765/dashboard.html
```

## Dynatrace

1. In Dynatrace, add a Kubernetes cluster and download the generated `dynakube.yaml`. It holds access tokens, so keep it out of Git.
2. Install the operator, then apply the file:

   ```bash
   helm install dynatrace-operator oci://public.ecr.aws/dynatrace/dynatrace-operator \
     --create-namespace --namespace dynatrace --atomic
   kubectl apply -f dynakube.yaml
   kubectl -n dynatrace get dynakube,pods
   ```

Problems I ran into:

| Symptom | Cause | Fix |
|---|---|---|
| ActiveGate stays `Pending` | No default StorageClass on a kubeadm cluster | Install one, such as local-path-provisioner, and mark it default |
| OneAgent `ImagePullBackOff` | Nodes cannot reach the tenant over HTTPS | `curl -I https://<tenant>.live.dynatrace.com/v2/` from a pod; 401 means it is reachable |
| `kubectl top` fails | metrics-server rejects kubelet certificates | Fix kubelet serving certificates; `--kubelet-insecure-tls` is for labs only |
