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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

on_error() {
  local rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf  '❌  Error: script failed with exit code %s\n' "$rc" >&2
  fi
}

trap on_error EXIT

die() { printf '❌  Error: %s\n' "$1" >&2; exit 1; }

retry() {
    local max_attempts=$1; shift
    local delay=$1; shift
    local attempt=1

    # echo "Executing command: $@ (max_attempts=$max_attempts, delay=${delay}s)"
    until "$@"; do
        if (( attempt >= max_attempts )); then
            echo "❌ Error: Command failed after $attempt attempts." >&2
            return 1
        fi
        
        local current_delay=$(( attempt * delay ))
        echo "⚠️ Command failed. Retrying $attempt of $max_attempts. Waiting ${current_delay}s..." >&2
        sleep "${current_delay}s"  # Exponential backoff
        
        ((attempt++))
    done
}


require_command() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

require_command envsubst
require_command sudo
require_command microk8s

KUBECTL="sudo microk8s kubectl"
HELM="sudo microk8s helm"
export NAMESPACE="${OBSERVABILITY_NAMESPACE:-observability}"

RETRY_ATTEMPTS=5
RETRY_DELAY=5

echo ""
echo "Finding YAML files in $SCRIPT_DIR..."
mapfile -t yamls < <(find "$SCRIPT_DIR" -maxdepth 1 -type f \( -iname "*.yaml" -o -iname "*.yml" \) | sort -r)

if [ "${#yamls[@]}" -eq 0 ]; then
  echo "INFO: No YAML files found in $SCRIPT_DIR"
  exit 0
fi

echo "Found ${#yamls[@]} YAML file(s)."
echo ""
echo "========== delete YAML Resources =========="
for f in "${yamls[@]}"; do
  echo ""
  echo "Deleting: $f"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst "$(printf '${%s} ' $(env | cut -d'=' -f1))" < "$f" | $KUBECTL delete --ignore-not-found=true -f -; then
    die "Failed to delete resources from $f after $RETRY_ATTEMPTS attempts"
  fi
done

# Install observability Definitions
echo ""
echo "========== Re-install observability =========="
mapfile -t yamls < <(find "$SCRIPT_DIR" -maxdepth 1 -type f \( -iname "*.yaml" -o -iname "*.yml" \) | sort)
echo "Found ${#yamls[@]} YAML file(s)."
echo ""
echo "========== apply YAML Resources =========="
for f in "${yamls[@]}"; do
  echo ""
  echo "Applying: $f"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst "$(printf '${%s} ' $(env | cut -d'=' -f1))" < "$f" | $KUBECTL apply -f -; then
    die "Failed to apply $f after $RETRY_ATTEMPTS attempts"
  fi
done

until ${KUBECTL} get secret -n "$NAMESPACE" alertmanager-smtp &>/dev/null; do
    echo "Waiting for Secret alertmanager-smtp..."
    sleep 5
done
echo " "
echo "========== Secret alertmanager-smtp exists! =========="
echo " "

# get info from the secret
export ALERTMANAGER_SECRET_NAME=$(sudo microk8s kubectl get secret -n "$NAMESPACE" | grep alertmanager-smtp | awk '{print $1}')
export ALERTMANAGER_USERNAME=$(sudo microk8s kubectl get secret "$ALERTMANAGER_SECRET_NAME" -n "$NAMESPACE" -o jsonpath='{.data.username}' | base64 --decode)
export ALERTMANAGER_PASSWORD=$(sudo microk8s kubectl get secret "$ALERTMANAGER_SECRET_NAME" -n "$NAMESPACE" -o jsonpath='{.data.password}' | base64 --decode)
export ALERTMANAGER_URL=$(sudo microk8s kubectl get secret "$ALERTMANAGER_SECRET_NAME" -n "$NAMESPACE" -o jsonpath='{.data.url}' | base64 --decode)

echo " "
echo "========== create alertmanager config =========="
echo " "

#      smtp_force_implicit_tls: true

cat << EOF > /tmp/alertmanager-config.yaml
alertmanager:
  enabled: true

  config:

    global:
      resolve_timeout: 5m
      smtp_smarthost: "${ALERTMANAGER_URL}"
      smtp_from: "${ALERTMANAGER_USERNAME}"
      smtp_auth_username: "${ALERTMANAGER_USERNAME}"
      smtp_auth_password_file: "/etc/alertmanager/secrets/alertmanager-smtp/password"
      smtp_require_tls: true

    route:
      receiver: webhook
      group_by:
        - alertname
        - namespace
        - severity
      group_wait: 30s
      group_interval: 5m
      repeat_interval: 4h

      routes:
        # Webhook-Ausfall muss zuerst matchen und direkt per E-Mail gehen.
        - receiver: webhook-failure-email
          matchers:
            - 'alertname=~"WebhookUnavailable|WebhookProbeMissing"'

        # Schweregrade getrennt gruppieren; alle gehen an den Webhook.
        - receiver: webhook
          matchers:
            - severity="critical"

        - receiver: webhook
          matchers:
            - severity="high"

        - receiver: webhook
          matchers:
            - severity="medium"

        - receiver: webhook
          matchers:
            - severity="low"

    receivers:
      - name: webhook
        webhook_configs:
          - url: "http://webhook-webhook.webhook.svc.cluster.local:8080/webhook/test"
            send_resolved: true

      - name: webhook-failure-email
        email_configs:
          - to: "alfred@slainte.or.at"
            send_resolved: true

  alertmanagerSpec:
    secrets:
      - alertmanager-smtp

prometheus:
  prometheusSpec:
    additionalScrapeConfigs:
      - job_name: webhook
        metrics_path: /probe
        params:
          module: [http_2xx]
        static_configs:
          - targets:
              - "http://webhook-webhook.webhook.svc.cluster.local:8080//healthz"
        relabel_configs:
          - source_labels: [__address__]
            target_label: __param_target
          - source_labels: [__param_target]
            target_label: instance
          - target_label: __address__
            replacement: blackbox-exporter.observability.svc.cluster.local:9115
EOF

echo " "
echo "========== apply blackbox-exporter resources =========="
echo " "

cat << EOF | ${KUBECTL} apply -f -
apiVersion: v1
kind: ConfigMap
metadata:
  name: blackbox-exporter
  namespace: observability
data:
  config.yml: |
    modules:
      http_2xx:
        prober: http
        timeout: 5s
        http:
          method: GET
          valid_status_codes: [200]
          follow_redirects: true
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: blackbox-exporter
  namespace: observability
spec:
  replicas: 1
  selector:
    matchLabels:
      app: blackbox-exporter
  template:
    metadata:
      labels:
        app: blackbox-exporter
    spec:
      containers:
        - name: blackbox-exporter
          image: prom/blackbox-exporter:master-distroless
          args:
            - --config.file=/etc/blackbox_exporter/config.yml
          ports:
            - name: metrics
              containerPort: 9115
          volumeMounts:
            - name: config
              mountPath: /etc/blackbox_exporter
              readOnly: true
          securityContext:
            allowPrivilegeEscalation: false
            readOnlyRootFilesystem: true
            runAsNonRoot: true
      volumes:
        - name: config
          configMap:
            name: blackbox-exporter
---
apiVersion: v1
kind: Service
metadata:
  name: blackbox-exporter
  namespace: observability
spec:
  selector:
    app: blackbox-exporter
  ports:
    - name: metrics
      port: 9115
      targetPort: 9115
EOF

echo " "
echo "========== apply prometheus rules =========="
echo " "

cat << EOF | ${KUBECTL} apply -f -
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: webhook-availability
  namespace: observability
  labels:
    release: kube-prom-stack
spec:
  groups:
    - name: webhook.availability
      rules:
        - alert: WebhookUnavailable
          expr: probe_success{job="webhook"} == 0
          for: 2m
          labels:
            severity: critical
          annotations:
            summary: "Webhook ist nicht erreichbar"
            description: "Blackbox-Probe zum Webhook schlägt seit 2 Minuten fehl."

        - alert: WebhookProbeMissing
          expr: absent(probe_success{job="webhook"})
          for: 2m
          labels:
            severity: critical
          annotations:
            summary: "Webhook-Probe liefert keine Metriken"
            description: "Probe-Metrik fehlt. Blackbox Exporter, Scrape-Konfiguration oder Ziel prüfen."
EOF

# sudo microk8s enable observability \
#   --kube-prometheus-stack-values=/tmp/alertmanager-config.yaml

echo " "
echo "========== upgrade kube-prom-stack =========="
echo " "

CHART_VERSION=$(sudo microk8s helm3 list -n "$NAMESPACE" -f '^kube-prom-stack$' -o json | jq -r '.[0].chart' | sed 's/.*-//')
sudo microk8s helm3 upgrade kube-prom-stack kube-prometheus-stack \
  --repo https://prometheus-community.github.io/helm-charts \
  --version "$CHART_VERSION" \
  --namespace "$NAMESPACE" \
  --reuse-values \
  -f /tmp/alertmanager-config.yaml

exit