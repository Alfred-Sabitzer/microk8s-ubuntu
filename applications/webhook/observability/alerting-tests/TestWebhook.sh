#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
get "$WEB${HEALTH_PATH:-/healthz}" >/dev/null
get "$WEB/metrics" | grep -E '^# (HELP|TYPE) alertmanager_webhook_requests_total|^alertmanager_webhook_requests_total' >/dev/null
if [[ ${ALLOW_NOTIFICATIONS:-0} == 1 ]]; then
  jq -n --arg id "$RUN_ID" --arg now "$(date -u +%FT%TZ)" '{version:"4",groupKey:$id,truncatedAlerts:0,status:"firing",receiver:"webhook",groupLabels:{alertname:"DirectWebhookTest"},commonLabels:{alertname:"DirectWebhookTest",severity:"critical",test_id:$id},commonAnnotations:{summary:"Synthetic webhook test"},externalURL:"http://localhost:9093",alerts:[{status:"firing",labels:{alertname:"DirectWebhookTest",severity:"critical",test_id:$id},annotations:{summary:"Synthetic webhook test"},startsAt:$now,endsAt:"0001-01-01T00:00:00Z",generatorURL:"",fingerprint:$id}]}' | curl -fsS --max-time 30 -H 'Content-Type: application/json' --data-binary @- "$WEB/"
fi
echo 'PASS: webhook HTTP checks; delivery not verified'
