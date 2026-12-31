# Troubleshooting

## Work from the outside in

```bash
# 1. Does the Gateway have an address, and is it Programmed?
kubectl -n demo describe gateway gateway

# 2. Is each route Accepted, with ResolvedRefs?
kubectl -n demo describe httproute

# 3. Does the data-plane Service have endpoints?
kubectl -n demo get svc,endpointslices

# 4. What did NGINX receive?
kubectl -n demo exec deployment/gateway-nginx -- nginx -T | grep -E 'listen|server_name|proxy_pass'

# 5. Logs: data plane, then control plane
kubectl -n demo logs deployment/gateway-nginx
kubectl -n nginx-gateway logs deployment/ngf-nginx-gateway-fabric
```

| Symptom | Likely cause |
|---|---|
| No external address | No load balancer, or MetalLB pool missing or full |
| Address answers ping but not HTTP | Data-plane pod not ready |
| 404 | Host or path does not match any HTTPRoute |
| 500 | A backend Service in the route does not exist |
| 502 or 504 | Backend pods down, or a NetworkPolicy blocks them |
| `RefNotPermitted` | Cross-namespace reference without a `ReferenceGrant` |
| NodePort works on one node only | `externalTrafficPolicy: Local` is the default; use the node that runs the pod |
| Works once, then 429 | Rate limit; expected if every client shares one source IP |

## Case study: Gateway up, but nothing answered

A lab cluster with NGINX Plus and MetalLB. The Gateway was accepted, but the external address and the NodePort both refused connections.

**What I saw**

- A manually created Service, `gateway-service`, had no endpoints
- The data-plane pod was running but not ready: `/readyz` on 8081 refused connections
- NGINX Agent logs showed timeouts to the control-plane Service on port 443

**Cause 1: the agent could not reach the control plane.** The control-plane Service pointed at the wrong port, so the data plane never received its configuration and never became ready. It must map 443 to 8443, which is what the Helm chart sets:

```bash
kubectl -n nginx-gateway get svc ngf-nginx-gateway-fabric -o jsonpath='{.spec.ports}'
```

**Cause 2: the manual Service used the wrong target port.** It sent traffic to 8080, while NGINX listened on 80, the Gateway's listener port. I corrected `targetPort`, and traffic flowed.

**Then a different page appeared for some hosts.** NGF creates one NGINX server per hostname. A request whose `Host` header matches no route gets the default server, not your app. Test with the real hostname:

```bash
curl --resolve app-test.example.com:80:<address> http://app-test.example.com/
```

**What I would do differently**

- Not create a Service by hand. NGF already creates one for each Gateway.
- Not patch Services that Helm manages. Fix the values, then run `helm upgrade`.
- Check the agent logs first. An unready data plane usually means it has no configuration yet.
