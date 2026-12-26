#!/usr/bin/env bash

set -Eeuo pipefail

ACTION="${1:-check}"
ENVIRONMENT_FILE="${2:-podman_webanalytics.env}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

die() {
  printf '❌ ERROR: %s\n' "$*" >&2
  exit 1
}

HELM=(sudo microk8s.helm)
KUBECTL="sudo microk8s.kubectl"

main() {
  cd "$SCRIPT_DIR"
  [[ -r "$ENVIRONMENT_FILE" ]] || die "Environment file is not readable: $ENVIRONMENT_FILE"
  # shellcheck disable=SC1090
  source "$ENVIRONMENT_FILE"

  : "${TARGET_NAMESPACE:=test}"
  : "${RELEASE_NAME:=test}"
  : "${tag:=latest}"
  : "${project:=test}"
  : "${image:=test}"
  : "${digest:=}"
  : "${HARBOR_LINK:=harbor.test.slainte.at}"

#   cat << EOF
#    ${HELM[@]} upgrade --install "$RELEASE_NAME" "$SCRIPT_DIR" \
#         --namespace "$TARGET_NAMESPACE" \
#         --create-namespace \
#         --set "build.tool=${webanalytics_BUILD}" \
#         --set "image.tag=${webanalytics_TAG}" \
#         --set "image.project=${webanalytics_PROJECT}" \
#         --set "image.repository=${webanalytics_IMAGE}" \
#         --set "image.registry=${HARBOR_LINK}" \
#         --set "image.webanalytics_DIGEST=${webanalytics_DIGEST}" \
#         --set "image.webanalytics_HARBOR_LINK=${webanalytics_HARBOR_LINK}" \
#         --set "image.webanalytics_BUILD=${webanalytics_BUILD}" \
#         --set "image.webanalytics_TAG=${webanalytics_TAG}" \
#         --set "image.webanalytics_PROJECT=${webanalytics_PROJECT}" \
#         --set "image.webanalytics_IMAGE=${webanalytics_IMAGE}" \
#         --set "image.webanalytics_DIGEST=${webanalytics_DIGEST}" \
#         --set "image.geoipupdate_HARBOR_LINK=${geoipupdate_HARBOR_LINK}" \
#         --set "image.geoipupdate_BUILD=${geoipupdate_BUILD}" \
#         --set "image.geoipupdate_TAG=${geoipupdate_TAG}" \
#         --set "image.geoipupdate_PROJECT=${geoipupdate_PROJECT}" \
#         --set "image.geoipupdate_IMAGE=${geoipupdate_IMAGE}" \
#         --set "image.geoipupdate_DIGEST=${geoipupdate_DIGEST}" \
#         --set "image.postgres_HARBOR_LINK=${postgres_HARBOR_LINK}" \
#         --set "image.postgres_BUILD=${postgres_BUILD}" \
#         --set "image.postgres_TAG=${postgres_TAG}" \
#         --set "image.postgres_PROJECT=${postgres_PROJECT}" \
#         --set "image.postgres_IMAGE=${postgres_IMAGE}" \
#         --set "image.postgres_DIGEST=${postgres_DIGEST}"
# EOF

  case "$ACTION" in
    install|redeploy)
      "${HELM[@]}" upgrade --install "$RELEASE_NAME" "$SCRIPT_DIR" \
        --namespace "$TARGET_NAMESPACE" \
        --create-namespace \
        --set "build.tool=${webanalytics_BUILD}" \
        --set "image.tag=${webanalytics_TAG}" \
        --set "image.project=${webanalytics_PROJECT}" \
        --set "image.repository=${webanalytics_IMAGE}" \
        --set "image.registry=${HARBOR_LINK}" \
        --set "image.webanalytics_DIGEST=${webanalytics_DIGEST}" \
        --set "image.webanalytics_HARBOR_LINK=${webanalytics_HARBOR_LINK}" \
        --set "image.webanalytics_BUILD=${webanalytics_BUILD}" \
        --set "image.webanalytics_TAG=${webanalytics_TAG}" \
        --set "image.webanalytics_PROJECT=${webanalytics_PROJECT}" \
        --set "image.webanalytics_IMAGE=${webanalytics_IMAGE}" \
        --set "image.webanalytics_DIGEST=${webanalytics_DIGEST}" \
        --set "image.geoipupdate_HARBOR_LINK=${geoipupdate_HARBOR_LINK}" \
        --set "image.geoipupdate_BUILD=${geoipupdate_BUILD}" \
        --set "image.geoipupdate_TAG=${geoipupdate_TAG}" \
        --set "image.geoipupdate_PROJECT=${geoipupdate_PROJECT}" \
        --set "image.geoipupdate_IMAGE=${geoipupdate_IMAGE}" \
        --set "image.geoipupdate_DIGEST=${geoipupdate_DIGEST}" \
        --set "image.postgres_HARBOR_LINK=${postgres_HARBOR_LINK}" \
        --set "image.postgres_BUILD=${postgres_BUILD}" \
        --set "image.postgres_TAG=${postgres_TAG}" \
        --set "image.postgres_PROJECT=${postgres_PROJECT}" \
        --set "image.postgres_IMAGE=${postgres_IMAGE}" \
        --set "image.postgres_DIGEST=${postgres_DIGEST}" \
        -f values.yaml
      ;;

#        --set "cnpg.imageName=${postgres_HARBOR_LINK}/ghcr.io/${postgres_IMAGE}:${postgres_TAG}" \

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
    lint)
      "${HELM[@]}" lint "$SCRIPT_DIR" -f values.yaml

      ;;
    debug)
      "${HELM[@]}" template --debug "$RELEASE_NAME" "$SCRIPT_DIR" -f values.yaml
 
      ;;
    *)
      die "⚠️ Usage: $0 {install|redeploy|delete|check|check-all|lint|debug} [environment-file]"
      ;;
  esac

  log "👍 Helm $ACTION completed successfully"
}

main