# Moving from an Ingress controller to NGF

The community `ingress-nginx` controller was [retired in March 2026](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/) and gets no more security fixes. This guide moves its traffic to NGF step by step, with both running side by side.

## What maps to what

| Ingress | Gateway API and NGF |
|---|---|
| `IngressClass` | `GatewayClass` |
| Controller Service and ports | `Gateway` listeners |
| `Ingress` rules | `HTTPRoute` |
| TLS secret on the Ingress | `certificateRefs` on the Gateway listener |
| Canary annotations | `weight` on `backendRefs` |
| Header annotations | `RequestHeaderModifier`, `ResponseHeaderModifier` |
| Rewrite and redirect annotations | `URLRewrite`, `RequestRedirect` |
| `limit-rps` | `RateLimitPolicy` |
| `proxy-body-size` | `ClientSettingsPolicy` |
| Proxy timeouts and buffering | `ProxySettingsPolicy` |
| Snippets | `SnippetsFilter` or `SnippetsPolicy`, off by default |

FastCGI has no Gateway API equivalent. Put an HTTP server in front of those workloads first.

## Steps

1. **Back up and list what you have.**

   ```bash
   kubectl get ingress -A -o yaml > ingress-backup.yaml
   ```

2. **Install NGF next to the old controller.** Each gets its own address.

3. **Convert.** [ingress2gateway](https://github.com/kubernetes-sigs/ingress2gateway) writes a first draft. It does not translate every annotation, so read its warnings.

   ```bash
   go install github.com/kubernetes-sigs/ingress2gateway@v1.2.0
   ingress2gateway print --providers=ingress-nginx --all-namespaces > gateway-api.yaml
   ```

4. **Review, then apply.** Set `gatewayClassName: nginx` and add the policies from the table above.

   ```bash
   kubectl apply -f gateway-api.yaml
   kubectl get gateway,httproute -A
   ```

5. **Compare both paths** before touching DNS.

   ```bash
   curl -I --resolve app-test.example.com:80:<old-ip> http://app-test.example.com/
   curl -I --resolve app-test.example.com:80:<new-ip> http://app-test.example.com/
   ```

6. **Cut over** by moving DNS or the upstream load balancer pool. Keep the old controller until you are sure; moving back is the rollback.

7. **Clean up** the old Ingress resources and controller.

## Behind F5 BIG-IP

```text
Client -> BIG-IP (edge rate limiting, optional WAF) -> NGF (routing, policies) -> Services
```

With SNAT on BIG-IP, NGF sees BIG-IP's address, so every client shares one rate limit. To fix it, insert `X-Forwarded-For` on BIG-IP and trust only its addresses in NGF:

```yaml
nginx:
  config:
    rewriteClientIP:
      mode: XForwardedFor
      setIPRecursively: true
      trustedAddresses:
        - type: CIDR
          value: 192.0.2.10/32
```

Never trust a wide range: anyone inside it can forge the header.

Where to limit traffic:

| Need | Best place |
|---|---|
| Floods and brute force | BIG-IP, before traffic reaches the cluster |
| Simple per-route limits | NGF; counted on each data-plane pod |
| Limits per customer or API key | An API gateway with shared state |

## Checklist

**Before**
- [ ] Every Ingress annotation has a replacement or a decision
- [ ] Certificates exist; a `ReferenceGrant` covers any in another namespace
- [ ] Rollback is written down and tested

**Status**
- [ ] Gateway is `Programmed`
- [ ] Each HTTPRoute is `Accepted` and `ResolvedRefs`

**Traffic**
- [ ] Responses match the old controller
- [ ] Access logs show real client IPs
- [ ] Timeouts, body size and rate limits behave as expected

**After**
- [ ] Alerts cover latency and 5xx errors
- [ ] Old controller and its RBAC are removed
