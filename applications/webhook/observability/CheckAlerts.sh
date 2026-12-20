
#!/bin/bash
############################################################################################
#
# Install and configure additional observability resources on MicroK8s.
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

K=(sudo microk8s kubectl)

echo "=== Alertmanager ==="
"${K[@]}" get alertmanager -A

echo "=== AlertmanagerConfig ==="
"${K[@]}" get alertmanagerconfig -A

echo "=== Prometheus Rules ==="
"${K[@]}" get prometheusrule -n observability

echo "=== Service Monitors ==="
"${K[@]}" get servicemonitor -n observability

echo "=== Probes ==="
"${K[@]}" get probe -n observability

echo "=== SMTP Secret ==="
"${K[@]}" get secret alertmanager-smtp \
  -n observability

echo "=== Webhook Service ==="
"${K[@]}" get svc webhook-webhook \
  -n webhook

echo "=== Webhook EndpointSlices ==="
"${K[@]}" get endpointslices \
  -n webhook \
  -l kubernetes.io/service-name=webhook-webhook

echo "=== Observability Pods ==="
"${K[@]}" get pods -n observability

echo "=== Webhook Pods ==="
"${K[@]}" get pods -n webhook

cat << EOF
Zusätzlich sollten folgende PromQL-Ausdrücke in Prometheus überprüft werden:

PromQL	Erwartetes Ergebnis
up{job="alertmanager-webhook"}	1
probe_success{job="webhook"}	1
alertmanager_config_last_reload_successful	1
increase(alertmanager_notifications_failed_total[5m])	0 bei fehlerfreiem Betrieb
increase(alertmanager_webhook_requests_total{status="error"}[5m])	0 bei fehlerfreiem Betrieb
EOF
