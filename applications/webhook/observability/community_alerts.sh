#!/bin/bash
############################################################################################
#
# Install Community Alerts - see https://samber.github.io/awesome-prometheus-alerts/
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

KUBECTL_CMD="sudo microk8s kubectl"
BASE_URL="https://raw.githubusercontent.com/samber/awesome-prometheus-alerts/refs/heads/master/dist/rules"

# Liste im Format "PrometheusRule-Name|Pfad-im-Repo"
RULES=(
  "community-velero|velero/embedded-exporter.yml"
  "community-blackbox-exporter|blackbox/blackbox-exporter.yml"
  "community-istio|istio/embedded-exporter.yml"
  "community-kubernetes|kubernetes/kubestate-exporter.yml"
  "community-cert-manager|cert-manager/embedded-exporter.yml"
  "community-kyverno|kyverno/embedded-exporter.yml"
  "community-ceph|ceph/embedded-exporter.yml"
  "community-thanos|thanos/thanos-compactor.yml"
  "community-loki|loki/embedded-exporter.yml"
)

do_apply () {
  local pname="$1"
  local url="$2"
  local tmp_file="/tmp/${pname}.yaml"

  # Datei direkt nach /tmp herunterladen (-q = quiet, -O = Output-Datei)
  wget -qO "${tmp_file}" "${url}"

  # YAML inklusive 'spec:' und 2 Leerzeichen Einrückung für 'groups:' anwenden
  cat << EOF | ${KUBECTL_CMD} apply -f -
---
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: ${pname}
  namespace: observability
  labels:
    release: kube-prom-stack
spec:
$(sed 's/^/  /' "${tmp_file}")
---
EOF

  rm -f "${tmp_file}"
}

for entry in "${RULES[@]}"; do
  PNAME="${entry%%|*}"
  RULE_PATH="${entry#*|}"
  do_apply "${PNAME}" "${BASE_URL}/${RULE_PATH}"
done

echo "Community-alerts added."
