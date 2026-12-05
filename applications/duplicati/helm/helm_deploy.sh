#!/usr/bin/env bash

set -Eeuo pipefail

ACTION="${1:-check}"
ENVIRONMENT_FILE="${2:-duplicati.env}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

die() {
  printf '❌ ERROR: %s\n' "$*" >&2
  exit 1
}

HELM=(sudo microk8s.helm)

main() {
  cd "$SCRIPT_DIR"
  [[ -r "$ENVIRONMENT_FILE" ]] || die "Environment file is not readable: $ENVIRONMENT_FILE"
  # shellcheck disable=SC1090
  source "$ENVIRONMENT_FILE"

  : "${TARGET_NAMESPACE:=duplicati}"
  : "${RELEASE_NAME:=duplicati}"
  : "${tag:=latest}"
  : "${project:=duplicati}"
  : "${image:=duplicati}"
  : "${digest:=}"
  : "${HARBOR_LINK:=harbor.test.slainte.at}"

  case "$ACTION" in
    install|redeploy)
      "${HELM[@]}" upgrade --install "$RELEASE_NAME" "$SCRIPT_DIR" \
        --namespace "$TARGET_NAMESPACE" \
        --create-namespace \
        --set "image.registry=$HARBOR_LINK" \
        --set "image.tag=$tag" \
        --set "image.project=$project" \
        --set "image.repository=$image" \
        --set "image.digest=$digest" \
        --set "buildInfo.tool=$build" \
        --set "istio.enabled=true" \
        --set "istio.enabled=true" \
        --set "istio.gateway=istio-gateways/slainte-at" \
        --set "istio.host=${project}.${K8S_ENVIRONMENT}.slainte.at" \
        --set "duplicati.extraArgs[0]=--webservice-allowed-hostnames=${project}.${K8S_ENVIRONMENT}.slainte.at" \
        --set "autoscaling.enabled=false" \
        --set "persistence.config.enabled=false" \
        --set "persistence.source.enabled=false" \
        --set "persistence.backups.enabled=false" 
      ;;
    delete)
      "${HELM[@]}" uninstall --ignore-not-found --namespace "$TARGET_NAMESPACE" "$RELEASE_NAME"
      ;;
    check)
      "${HELM[@]}" list --namespace "$TARGET_NAMESPACE"
      "${HELM[@]}" status --namespace "$TARGET_NAMESPACE" "$RELEASE_NAME" --show-desc --show-resources
      ;;
    check-all)
      "${HELM[@]}" list --namespace "$TARGET_NAMESPACE"
      "${HELM[@]}" get all --namespace "$TARGET_NAMESPACE" "$RELEASE_NAME"
      "${HELM[@]}" get values --namespace "$TARGET_NAMESPACE" "$RELEASE_NAME"
      ;;
    *)
      die "⚠️ Usage: $0 {install|redeploy|delete|check|check-all} [environment-file]"
      ;;
  esac

  log "👍 Helm $ACTION completed successfully"
}

main
