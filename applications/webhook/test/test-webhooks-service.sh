#!/bin/bash
############################################################################################
#
# Test Webhook via k8s-service
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail


set -u

namespace="${1:-webhook}"
service="${2:-webhook}"

if ! command -v sudo microk8s >/dev/null 2>&1 && ! command -v kubectl >/dev/null 2>&1; then
  echo "Error: neither sudo microk8s nor kubectl is available in PATH." >&2
  exit 1
fi

kubectl_cmd="sudo kubectl"
if command -v sudo microk8s >/dev/null 2>&1; then
  kubectl_cmd="sudo microk8s kubectl"
fi

echo "Looking for Service matching '${service}' in namespace '${namespace}'..."
service=$($kubectl_cmd get service -n "${namespace}" --no-headers 2>/dev/null | grep -i "${service}" | awk '{print $1}' || true)
if [ -z "${service}" ]; then
  echo "Error: No pod matching '${service}' found in namespace '${namespace}'." >&2
  $kubectl_cmd get services -n "${namespace}" || true
  exit 2
fi

ip=$($kubectl_cmd get services -n ${namespace} ${service} -o jsonpath='{.spec.clusterIP}')

./test-webhooks.sh "$ip:8080"

