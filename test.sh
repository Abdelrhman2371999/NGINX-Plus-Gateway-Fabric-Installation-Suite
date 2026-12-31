#!/usr/bin/env bash
# Checks the demo and exits non-zero if any check fails.
# Usage: ./test.sh <gateway-ip> [http-port] [https-port]
set -uo pipefail

[[ $# -ge 1 && $1 != -* ]] || { sed -n '3s/^# \{0,1\}//p' "$0" >&2; exit 2; }
ip=$1 http=${2:-80} https=${3:-443}
host=app-test.example.com
base="https://${host}:${https}"
failed=0

pass() { local name=$1; printf 'PASS  %s\n' "$name"; }
fail() { local name=$1; printf 'FAIL  %s\n' "$name"; failed=$((failed + 1)); }
check() {
  local name=$1 expected=$2 actual=$3
  if [[ $actual == "$expected" ]]; then
    pass "$name"
  else
    fail "$name (expected '$expected', got '$actual')"
  fi
}

# -k because the demo uses a self-signed certificate.
req() {
  curl -sk --max-time 10 --resolve "${host}:${https}:${ip}" --resolve "${host}:${http}:${ip}" "$@"
}
code() { req -o /dev/null -w '%{http_code}' "$@"; }

if [[ ${SKIP_K8S:-0} != 1 ]]; then
  echo "== Resources"
  k() { kubectl -n demo wait --timeout=60s "$@" >/dev/null; }
  if k --for=condition=Programmed gateway/gateway; then pass "Gateway is Programmed"; else fail "Gateway is not Programmed"; fi
  for r in https-redirect coffee tea; do
    check "HTTPRoute ${r} is Accepted" True "$(kubectl -n demo get httproute "$r" \
      -o jsonpath='{.status.parents[0].conditions[?(@.type=="Accepted")].status}')"
  done
fi

echo "== Routing"
check "HTTP redirects to HTTPS" 301 "$(code "http://${host}:${http}/tea")"
check "GET /coffee" 200 "$(code "${base}/coffee")"
check "GET /tea" 200 "$(code "${base}/tea")"
check "Unknown path" 404 "$(code "${base}/nope")"

headers=$(req -o /dev/null -D - "${base}/coffee" | tr -d '\r')
for h in X-Content-Type-Options X-Frame-Options; do
  if grep -qi "^${h}: ." <<<"$headers"; then pass "$h header"; else fail "$h header is missing"; fi
done

echo "== Canary (200 requests, expecting about 10%)"
canary=$(for ((i = 0; i < 200; i++)); do req "${base}/coffee"; done | grep -c 'Server name: coffee-canary')
if ((canary >= 5 && canary <= 45)); then pass "${canary}/200 went to the canary"; else fail "${canary}/200 went to the canary"; fi

echo "== Rate limit (60 parallel requests to /tea)"
limited=$(for ((i = 0; i < 60; i++)); do
  code "${base}/tea" &
  printf '\n'
done | grep -o 429 | wc -l | tr -d ' ')
if ((limited > 0)); then pass "${limited}/60 got 429"; else fail "no request got 429"; fi

echo
if ((failed)); then echo "${failed} check(s) failed"; exit 1; fi
echo "All checks passed"
