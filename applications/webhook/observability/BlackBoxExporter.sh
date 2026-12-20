#!/bin/bash
############################################################################################
#
# For independent monitoring of HTTP availability, I also recommend the Prometheus Blackbox Exporter.
# It is not necessarily part of the MicroK8s Observability add-on and may need to be installed separately.
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

KUBECTL="sudo microk8s kubectl"
HELM="sudo microk8s helm"

export NAMESPACE="${NAMESPACE:-observability}"

${HELM} repo add prometheus-community  https://prometheus-community.github.io/helm-charts
${HELM} repo update

echo "Uninstalling any existing BlackBoxExporter..."
${HELM}  uninstall blackbox-exporter --namespace "$NAMESPACE" --ignore-not-found=true

echo "Installing BlakboxExporter Helm chart..."
${HELM} upgrade  blackbox-exporter prometheus-community/prometheus-blackbox-exporter \
    --namespace "$NAMESPACE" \
    --wait 
  
exit