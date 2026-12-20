#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
require_send
NAME="alerting-test-$RUN_ID"
NS="observability"
cleanup() { "${K[@]}" delete prometheusrule "$NAME" -n "$NS" --ignore-not-found >/dev/null; }
trap cleanup EXIT
cat <<YAML | "${K[@]}" apply -f -
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: $NAME
  namespace: $NS
  labels:
    release: ${PROM_RELEASE:-kube-prom-stack}
spec:
  groups:
    - name: $NAME
      interval: 15s
      rules:
        - alert: WebhookEndToEndTest
          expr: vector(1)
          for: 15s
          labels:
            severity: critical
            test_id: "$RUN_ID"
          annotations:
            summary: Synthetic end-to-end test
YAML
firing() { query "ALERTS{alertname=\"WebhookEndToEndTest\",alertstate=\"firing\",test_id=\"$RUN_ID\"}" | jq -e '.data.result|length>0' >/dev/null; }
wait_for firing
wait_for route_seen WebhookEndToEndTest webhook
sleep "${GROUP_WAIT_SECONDS:-40}"
echo 'PASS: rule firing and Alertmanager routing; downstream delivery requires independent evidence'
