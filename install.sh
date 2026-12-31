#!/usr/bin/env bash
# Installs NGINX Gateway Fabric with Helm. Safe to run again.
# Usage: ./install.sh oss [extra helm args]
#        ./install.sh plus <license.jwt> [extra helm args]
set -euo pipefail

NGF_VERSION=${NGF_VERSION:-2.9.2}
NAMESPACE=nginx-gateway
usage() { sed -n '3,4s/^# \{0,1\}//p' "$0" >&2; exit 2; }

edition=${1:-}
case $edition in
  oss) shift ;;
  plus)
    jwt=${2:-}
    [[ -n $jwt ]] || usage
    [[ -s $jwt ]] || { echo "License file not found or empty: $jwt" >&2; exit 1; }
    jwt=$(realpath "$jwt")
    shift 2
    ;;
  *) usage ;;
esac

cd "$(dirname "$0")"

for tool in kubectl helm; do
  command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 1; }
done

echo "==> Gateway API CRDs"
kubectl kustomize "https://github.com/nginx/nginx-gateway-fabric/config/crd/gateway-api/standard?ref=v${NGF_VERSION}" |
  kubectl apply --server-side -f -

echo "==> Namespace and secrets"
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -
if [[ $edition == plus ]]; then
  kubectl -n "$NAMESPACE" create secret docker-registry nginx-plus-registry-secret \
    --docker-server=private-registry.nginx.com \
    --docker-username="$(tr -d '\r\n' <"$jwt")" --docker-password=none \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n "$NAMESPACE" create secret generic nplus-license \
    --from-file=license.jwt="$jwt" --dry-run=client -o yaml | kubectl apply -f -
fi

echo "==> NGINX Gateway Fabric ${NGF_VERSION} (${edition})"
helm upgrade --install ngf oci://ghcr.io/nginx/charts/nginx-gateway-fabric \
  --version "$NGF_VERSION" --namespace "$NAMESPACE" \
  -f "helm/values-${edition}.yaml" "$@" --wait --timeout 5m

kubectl wait --for=condition=Accepted gatewayclass/nginx --timeout=60s
echo "Done. Next: kubectl apply -k examples/demo"
