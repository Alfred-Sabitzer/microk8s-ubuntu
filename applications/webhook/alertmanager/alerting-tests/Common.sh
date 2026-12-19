#!/usr/bin/env bash
set -euo pipefail
K=(sudo microk8s kubectl)


namespace="${1:-observability}"
NS=${NS:-observability}
service="${2:-alertmanager}"
kubectl_cmd="sudo microk8s kubectl"

echo "Looking for Service matching '${service}' in namespace '${namespace}'..."
service=$($kubectl_cmd get service -n "${namespace}" --no-headers 2>/dev/null | grep -i "${service}" | awk '{print $1}' || true)
if [ -z "${service}" ]; then
  echo "Error: No pod matching '${service}' found in namespace '${namespace}'." >&2
  $kubectl_cmd get services -n "${namespace}" || true
  exit 2
fi

ip=$($kubectl_cmd get services -n ${namespace} ${service} -o jsonpath='{.spec.clusterIP}')
ALERTMANAGER_URL="${ALERTMANAGER_URL:-http://${ip}:9093}"

ip=$($kubectl_cmd get services -n ${namespace} ${service} -o jsonpath='{.spec.clusterIP}')
PROM=${PROMETHEUS_URL:-http://${ip}:9090}

ip=$($kubectl_cmd get services -n ${namespace} ${service} -o jsonpath='{.spec.clusterIP}')
WEB=${WEBHOOK_URL:-http://${ip}:8080}


TIMEOUT=${TIMEOUT:-180}
RUN_ID=${RUN_ID:-$(date +%s)-$$}
for cmd in curl jq; do command -v "$cmd" >/dev/null; done
get() { curl -fsS --max-time 10 "$1"; }
query() { curl -fsS --max-time 10 -G "$PROM/api/v1/query" --data-urlencode "query=$1"; }
wait_for() { local end=$((SECONDS+TIMEOUT)); until "$@"; do if (( SECONDS >= end )); then echo 'FAIL: timeout' >&2; return 1; fi; sleep 5; done; }
require_send() { [[ ${ALLOW_NOTIFICATIONS:-0} == 1 ]] || { echo 'Set ALLOW_NOTIFICATIONS=1 to send test notifications' >&2; exit 2; }; }
post_alert() { local name=$1 severity=$2 fallback=${3:-false}; jq -n --arg n "$name" --arg s "$severity" --arg f "$fallback" --arg id "$RUN_ID" --arg start "$(date -u +%FT%TZ)" --arg end "$(date -u -d '+10 minutes' +%FT%TZ)" '[{labels:{alertname:$n,severity:$s,fallback:$f,test_id:$id},annotations:{summary:"Synthetic integration test"},startsAt:$start,endsAt:$end}]' | curl -fsS --max-time 10 -H 'Content-Type: application/json' --data-binary @- "$AM/api/v2/alerts"; }
route_seen() { get "$AM/api/v2/alerts" | jq -e --arg id "$RUN_ID" --arg n "$1" --arg r "$2" 'any(.[]; .labels.test_id==$id and .labels.alertname==$n and any(.receivers[]?; .name==$r or (.name|endswith("/"+$r))))' >/dev/null; }
