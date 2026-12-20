#!/usr/bin/env bash
set -euo pipefail

K=(sudo microk8s kubectl)

get_ip() {
  local ns="$1"
  local pattern="$2"
  local svc ip

  #echo "Looking for Service matching '${pattern}' in namespace '${ns}'..." >&2
  svc=$("${K[@]}" get service -n "${ns}" --no-headers 2>/dev/null | grep -i "${pattern}" | awk '{print $1}' | head -n 1 || true)

  if [[ -z "${svc}" ]]; then
    echo "Error: No service matching '${pattern}' found in namespace '${ns}'." >&2
    "${K[@]}" get services -n "${ns}" >&2 || true
    return 2
  fi

  ip=$("${K[@]}" get service -n "${ns}" "${svc}" -o jsonpath='{.spec.clusterIP}')
  if [[ -z "${ip}" || "${ip}" == "None" ]]; then
    echo "Error: Service '${svc}' in namespace '${ns}' has no ClusterIP (got '${ip}')." >&2
    return 2
  fi
  # echo "Service $pattern is $ip"
  printf '%s\n' "${ip}"
}

AM="${ALERTMANAGER_URL:-http://$(get_ip "observability" "kube-prom-stack-kube-prome-alertmanager"):9093}"
PROM="${PROMETHEUS_URL:-http://$(get_ip "observability" "kube-prom-stack-kube-prome-prometheus"):9090}"
WEB="${WEBHOOK_URL:-http://$(get_ip "webhook" "webhook-webhook"):8080}"

TIMEOUT=${TIMEOUT:-180}
RUN_ID=${RUN_ID:-$(date +%s)-$$}

for cmd in curl jq; do
  command -v "$cmd" >/dev/null || { echo "Error: '$cmd' is required but not installed." >&2; exit 1; }
done

get() { curl -fsS --max-time 10 "$1"; }
query() { curl -fsS --max-time 10 -G "$PROM/api/v1/query" --data-urlencode "query=$1"; }
wait_for() {
  local end=$((SECONDS + TIMEOUT))
  until "$@"; do
    if (( SECONDS >= end )); then
      echo 'FAIL: timeout' >&2
      return 1
    fi
    sleep 5
  done
}
require_send() {
  [[ ${ALLOW_NOTIFICATIONS:-1} == 1 ]] || { echo 'Set ALLOW_NOTIFICATIONS=1 to send test notifications' >&2; exit 2; }
}
post_alert() {
  local name="$1" severity="$2" fallback="${3:-false}"
  jq -n \
    --arg n "$name" \
    --arg s "$severity" \
    --arg f "$fallback" \
    --arg id "$RUN_ID" \
    --arg start "$(date -u +%FT%TZ)" \
    --arg end "$(date -u -d '+10 minutes' +%FT%TZ)" \
    '[{labels:{alertname:$n,severity:$s,fallback:$f,test_id:$id},annotations:{summary:"Synthetic integration test"},startsAt:$start,endsAt:$end}]' \
    | curl -fsS --max-time 10 -H 'Content-Type: application/json' --data-binary @- "$AM/api/v2/alerts"
}
route_seen() {
  get "$AM/api/v2/alerts" | jq -e \
    --arg id "$RUN_ID" \
    --arg n "$1" \
    --arg r "$2" \
    'any(.[]; .labels.test_id==$id and .labels.alertname==$n and any(.receivers[]?; .name==$r or (.name|endswith("/"+$r))))' >/dev/null
}
