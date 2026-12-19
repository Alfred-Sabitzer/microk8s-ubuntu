#!/bin/bash
############################################################################################
#
# This test can be used to verify SMTP fallback routing without actually disabling the webhook.
# A port-forward to the Alertmanager port 9093 is required.
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

namespace="${1:-observability}"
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

curl --fail-with-body \
  -X POST \
  "${ALERTMANAGER_URL}/api/v2/alerts" \
  -H "Content-Type: application/json" \
  -d "[
    {
      \"labels\": {
        \"alertname\": \"WebhookFallbackTest\",
        \"severity\": \"critical\",
        \"fallback\": \"true\",
        \"component\": \"webhook\"
      },
      \"annotations\": {
        \"summary\": \"SMTP fallback test\",
        \"description\": \"Testing direct SMTP routing\"
      },
      \"startsAt\": \"$(date -u +%FT%TZ)\",
      \"endsAt\": \"$(date -u -d '+2 minutes' +%FT%TZ)\"
    }
  ]"

# This script creates a time-limited test alert that should be routed directly to the SMTP receiver. A successful HTTP response only confirms that the alert was accepted, not that the email was actually delivered.
