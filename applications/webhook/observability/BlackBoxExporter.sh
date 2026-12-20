#!/bin/bash
############################################################################################
#
# For independent monitoring of HTTP availability, I also recommend the Prometheus Blackbox Exporter.
# It is not necessarily part of the MicroK8s Observability add-on and may need to be installed separately.
#
############################################################################################
set -euo pipefail

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

KUBECTL="sudo microk8s kubectl"
HELM="sudo microk8s helm"

export NAMESPACE="${NAMESPACE:-observability}"
CHART_VERSION="${CHART_VERSION:-12.2.0}"

echo "Installing or upgrading BlackboxExporter Helm chart (${CHART_VERSION})..."
${HELM} upgrade --install blackbox-exporter oci://ghcr.io/prometheus-community/charts/prometheus-blackbox-exporter \
    --namespace "$NAMESPACE" \
    --create-namespace \
    --version "$CHART_VERSION" \
    --wait

exit 0
