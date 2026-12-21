#!/usr/bin/env bash
############################################################################################
# 
# Create Dashboard for Grafana
#
############################################################################################
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KUBECTL="sudo microk8s kubectl"
NAMESPACE="observability"
WAIT_SECONDS="${WAIT_SECONDS:-180}"
TMPDIR=$(mktemp -d)
name="webhook"

  # Fix datasource
  # sed -i \
  #   -e 's/\${DS_PROMETHEUS}/Prometheus/g' \
  #   -e 's/"datasource": null/"datasource": "Prometheus"/g' \
  #   -e 's/\${DS_LOKI}/loki/g' \
  #   -e 's/\${DS_PROMXY}/Prometheus/g' \
  #   -e 's/\${DS_PROMETHEUS-LAB}/Prometheus/g' \
  #   -e 's/-- Grafana --/Prometheus/g' \
  #   -e 's/\$Datasource/Prometheus/g' \
  #   "${TMPDIR}/${name}.json"

sed  \
-e 's/\${DS_PROMETHEUS}/Prometheus/g' \
-e 's/"datasource": null/"datasource": "Prometheus"/g' \
-e 's/\${DS_LOKI}/loki/g' \
-e 's/\${DS_PROMXY}/Prometheus/g' \
-e 's/\${DS_PROMETHEUS-LAB}/Prometheus/g' \
-e 's/-- Grafana --/Prometheus/g' \
-e 's/\$Datasource/Prometheus/g' \
"${SCRIPT_DIR}/${name}.json" > "${TMPDIR}/${name}.json"

echo "Creating ConfigMaps…"

for file in "${TMPDIR}"/*.json; do
  name=$(basename "$file" .json)

  ${KUBECTL} -n "${NAMESPACE}" delete configmap "grafana-dashboard-${name}" --ignore-not-found || true
  ${KUBECTL} -n "${NAMESPACE}" create configmap \
    "grafana-dashboard-${name}" \
    --from-file="${file}" \
    --dry-run=client -o yaml \
  | yq '
      .metadata.labels.grafana_dashboard = "1"
    ' \
  | ${KUBECTL} create --save-config=false -f -
done

echo "Done. Dashboards will appear in Grafana within ~30 seconds."
rm -rf ${TMPDIR}