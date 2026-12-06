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
KUBECTL="sudo microk8s.kubectl"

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
      # get info from the secret in Veleros Namespace
      export DUPLICATI_SECRET_NAME=$(sudo microk8s kubectl get secret -n "velero" | grep velero-s3-credentials | awk '{print $1}')
      export DUPLICATI_SECRET_KEY=$(sudo microk8s kubectl get secret "$DUPLICATI_SECRET_NAME" -n "velero" -o jsonpath='{.data.BucketInfo}' | base64 --decode)

      export DUPLICATI_BUCKET_NAME=$(jq -r '.spec.bucketName' <<< "$DUPLICATI_SECRET_KEY")
      export DUPLICATI_ENDPOINT=$(jq -r '.spec.secretS3.endpoint' <<< "$DUPLICATI_SECRET_KEY")

      export DUPLICATI_ACCESS_KEY=$(jq -r '.spec.secretS3.accessKeyID' <<< "$DUPLICATI_SECRET_KEY")
      export DUPLICATI_SECRET_KEY=$(jq -r '.spec.secretS3.accessSecretKey' <<< "$DUPLICATI_SECRET_KEY")

      cat << EOF | ${KUBECTL} apply -f -
      apiVersion: v1
      kind: Secret
      type: Opaque
      metadata:
        name: ${DUPLICATI_BUCKET_NAME}
        namespace: $TARGET_NAMESPACE
        labels:
          bucket: ${DUPLICATI_BUCKET_NAME}
      data:
        accessKeyID: $(echo -n ${DUPLICATI_ACCESS_KEY} | base64)
        endpoint: $(echo -n ${DUPLICATI_ENDPOINT} | base64)
        region: $(echo -n "default" | base64)
        secretAccessKey: $(echo -n ${DUPLICATI_SECRET_KEY} | base64)
EOF

      until ${KUBECTL} get secret -n "$TARGET_NAMESPACE" ${DUPLICATI_BUCKET_NAME} &>/dev/null; do
          echo "Waiting for Secret ${DUPLICATI_BUCKET_NAME}..."
          sleep 5
      done
      echo "Secret ${DUPLICATI_BUCKET_NAME} exists!"  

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
        --set "autoscaling.enabled=false" \
        --set "persistence.config.enabled=true" \
        --set "persistence.source.enabled=true" \
        --set "persistence.source.bucketName=${DUPLICATI_BUCKET_NAME}" \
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
