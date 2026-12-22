#!/bin/bash
############################################################################################
#
# cloudnative-pg       # (community) PostgreSQL operator CloudNativePG
#
############################################################################################
set -euo pipefail

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export NAMESPACE="${CNPG_SYSTEM_NAMESPACE:-cnpg-system}"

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

KUBECTL_CMD="sudo microk8s kubectl"
HELM="sudo microk8s helm3"

WAIT_SECONDS="${WAIT_SECONDS:-180}"
RETRY_ATTEMPTS="${RETRY_ATTEMPTS:-5}"
RETRY_DELAY="${RETRY_DELAY:-5}"

delete_yaml_resources() {
  local file="$1"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst < "$file" | ${KUBECTL_CMD} delete --ignore-not-found=true -f -; then
    die "Failed to delete resources from $file"
  fi
}

apply_yaml_resources() {
  local file="$1"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst < "$file" | ${KUBECTL_CMD} apply -f -; then
    die "Failed to apply $file after $RETRY_ATTEMPTS attempts"
  fi
}

echo "Checking if sudo microk8s is installed..."
if ! command -v sudo microk8s &> /dev/null; then
  echo "Error: sudo microk8s is not installed. Please install sudo microk8s first."
  exit 1
fi

echo ""
echo "Uninstall cloudnative-pg ..."
echo ""

${HELM} uninstall plugin-barman-cloud --ignore-not-found --namespace ${NAMESPACE}
${HELM} uninstall cnpg --ignore-not-found --namespace ${NAMESPACE}

echo ""
echo "Finding YAML files in $SCRIPT_DIR..."
mapfile -t yamls < <(find "$SCRIPT_DIR" -maxdepth 1 -type f \( -iname "*.yaml" -o -iname "*.yml" \) | sort)
echo "Found ${#yamls[@]} YAML file(s)."
echo ""
echo "========== apply YAML resources =========="
for f in "${yamls[@]}"; do
  echo ""
  echo "Applying: $f"
  apply_yaml_resources "$f"
done

echo ""
echo "Add cloudnative-pg to repo ..."
echo ""
${HELM} repo add cnpg https://cloudnative-pg.github.io/charts --force-update
${HELM} repo update

echo ""
echo "Install cloudnative-pg ..."
echo ""
${HELM} upgrade --install cnpg cnpg/cloudnative-pg \
  --namespace ${NAMESPACE} \
  --wait \
  --create-namespace \
  --set config.clusterWide=true
  
echo ""
echo "Install barman-cloud ..."
echo ""
${HELM} upgrade --install plugin-barman-cloud \
  --namespace ${NAMESPACE} \
  --wait \
  cnpg/plugin-barman-cloud

echo ""
echo "Check Installation ..."
echo ""
${KUBECTL_CMD} wait --for=condition=Established crd/clusters.postgresql.cnpg.io --timeout=120s
${KUBECTL_CMD} -n ${NAMESPACE} get deploy
${KUBECTL_CMD} -n ${NAMESPACE} rollout status deploy/plugin-barman-cloud

echo ""
echo "👍 cloudnative-pg is now ready to use via 'helm' command."
echo ""