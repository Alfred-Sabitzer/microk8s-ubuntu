#!/usr/bin/env bash
################################################################################
#
# Build and deploy images to Harbor Project webanalytics
#
################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition

set -Eeuo pipefail

###############################################################################
# Configuration
###############################################################################

BUILD="podman"
HARBOR_LINK="harbor.test.slainte.at"
PROJECT="webanalytics"
TAG="${TAG:-$(date +'%Y%m%d')}"

IMAGES=(
    "webanalytics:dockerfile:${TAG}"
    "geoipupdate:dockerfile_geoipupdate:${TAG}"
    "postgres:dockerfile_postgres:19.0-minimal-trixie-${TAG}"
)

###############################################################################
# Logging
###############################################################################

log() {
    printf '[%s] INFO: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

die() {
    printf '[%s] ERROR: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >&2
    exit 1
}

trap 'die "Command failed at line $LINENO: $BASH_COMMAND"' ERR

###############################################################################
# Requirements
###############################################################################

command -v "$BUILD" >/dev/null 2>&1 || die "$BUILD not found"

[[ -n "${HARBOR_USER:-}" ]] || die "HARBOR_USER is not set"
[[ -n "${HARBOR_PASSWORD:-}" ]] || die "HARBOR_PASSWORD is not set"

###############################################################################
# Temporary directory
###############################################################################

TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}

trap cleanup EXIT

###############################################################################
# Output files
###############################################################################

SIGN_SCRIPT="${BUILD}_${PROJECT}.sh"
ENV_FILE="${BUILD}_${PROJECT}.env"

: > "$SIGN_SCRIPT"
: > "$ENV_FILE"

chmod 600 "$ENV_FILE"

###############################################################################
# Harbor login
###############################################################################

log "Logging in to Harbor: $HARBOR_LINK"

printf '%s' "$HARBOR_PASSWORD" |
    "$BUILD" login "$HARBOR_LINK" \
        --username "$HARBOR_USER" \
        --password-stdin

###############################################################################
# Build and push function
###############################################################################

build_and_push() {

    local image="$1"
    local dockerfile="$2"
    local tag="$3"
    local image_ref="${HARBOR_LINK}/${PROJECT}/${image}:${tag}"
    local digest_file="${TMP_DIR}/${image}.digest"
    local digest

    log "Building image: $image"

    "$BUILD" build \
        --network=host \
        --no-cache \
        --force-rm \
        --file "$dockerfile" \
        --tag "$image_ref" \
        .

    log "Pushing image: $image_ref"

    "$BUILD" push \
        --digestfile "$digest_file" \
        "$image_ref"

    [[ -s "$digest_file" ]] || die "Could not retrieve digest for $image"

    digest="$(< "$digest_file")"

    [[ "$digest" =~ ^sha256:[a-f0-9]{64}$ ]] ||
        die "Invalid image digest for $image: $digest"

    log "Image pushed successfully: $image"
    log "Digest: $digest"

    {
        printf 'export %s_HARBOR_LINK=%q\n' "$image" "$HARBOR_LINK"
        printf 'export %s_BUILD=%q\n' "$image" "$BUILD"
        printf 'export %s_TAG=%q\n' "$image" "$tag"
        printf 'export %s_PROJECT=%q\n' "$image" "$PROJECT"
        printf 'export %s_IMAGE=%q\n' "$image" "$image"
        printf 'export %s_DIGEST=%q\n' "$image" "$digest"
        printf '\n'
    } >> "$ENV_FILE"

}

###############################################################################
# Build all images
###############################################################################

log "Starting build process"
log "Project: $PROJECT"
log "Tag: $TAG"

for entry in "${IMAGES[@]}"; do

    IFS=: read -r image dockerfile tag <<< "$entry"

    [[ -n "$image" && -n "$dockerfile" ]] ||
        die "Invalid image configuration: $entry"

    build_and_push "$image" "$dockerfile" "$tag"

done

###############################################################################
# Generate Cosign signing script
###############################################################################

log "Generating signing script: $SIGN_SCRIPT"

cat > "$SIGN_SCRIPT" <<'SIGN_SCRIPT'
#!/usr/bin/env bash
################################################################################
#
# Sign and verify Harbor images using Cosign.
#
# This script must run on the Kubernetes node where Harbor is running.
#
################################################################################

set -Eeuo pipefail

###############################################################################
# Configuration
###############################################################################

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

PROJECT="webanalytics"

IMAGES=(
    "webanalytics"
    "geoipupdate"
    "postgres"
)

###############################################################################
# Logging
###############################################################################

log() {
    printf '[%s] INFO: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

die() {
    printf '[%s] ERROR: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >&2
    exit 1
}

trap 'die "Command failed at line $LINENO: $BASH_COMMAND"' ERR

###############################################################################
# Load image information
###############################################################################

source "${SCRIPT_DIR}/podman_webanalytics.env"

###############################################################################
# Requirements
###############################################################################

command -v cosign >/dev/null 2>&1 || die "cosign not found"
command -v microk8s >/dev/null 2>&1 || die "microk8s not found"

###############################################################################
# Temporary directory
###############################################################################

TMP_DIR="$(mktemp -d)"
chmod 700 "$TMP_DIR"

cleanup() {
    rm -rf "$TMP_DIR"
}

trap cleanup EXIT

###############################################################################
# Get Harbor service information
###############################################################################

log "Retrieving Harbor service information"

HARBOR_IP="$(
    sudo microk8s kubectl get service harbor \
        -n harbor \
        -o jsonpath='{.spec.clusterIP}'
)"

HARBOR_PORT="$(
    sudo microk8s kubectl get service harbor \
        -n harbor \
        -o jsonpath='{.spec.ports[0].port}'
)"

[[ -n "$HARBOR_IP" && -n "$HARBOR_PORT" ]] ||
    die "Could not retrieve Harbor service information"

HARBOR_LINK="${HARBOR_IP}:${HARBOR_PORT}"

export DOCKER_CONFIG="${TMP_DIR}/docker"
mkdir -p "$DOCKER_CONFIG"

###############################################################################
# Get Cosign credentials from Kubernetes
###############################################################################

log "Retrieving Cosign credentials from Kubernetes"

get_secret() {

    local key="$1"

    sudo microk8s kubectl get secret harbor-cosign \
        -n "$PROJECT" \
        -o "jsonpath={.data.${key}}" |
        base64 --decode

}

COSIGN_USER="$(get_secret username)"
HARBOR_PASSWORD="$(get_secret password)"
COSIGN_PASSWORD="$(get_secret 'cosign\.password')"
COSIGN_PRIVATE_KEY="$(get_secret 'cosign\.key')"
COSIGN_PUBLIC_KEY="$(get_secret 'cosign\.pub')"

[[ -n "$COSIGN_USER" ]] || die "Cosign username is empty"
[[ -n "$HARBOR_PASSWORD" ]] || die "Harbor password is empty"
[[ -n "$COSIGN_PRIVATE_KEY" ]] || die "Cosign private key is empty"
[[ -n "$COSIGN_PUBLIC_KEY" ]] || die "Cosign public key is empty"

###############################################################################
# Prepare key files
###############################################################################

PRIVATE_KEY="${TMP_DIR}/cosign.key"
PUBLIC_KEY="${TMP_DIR}/cosign.pub"

printf '%s' "$COSIGN_PRIVATE_KEY" > "$PRIVATE_KEY"
printf '%s' "$COSIGN_PUBLIC_KEY" > "$PUBLIC_KEY"

chmod 600 "$PRIVATE_KEY" "$PUBLIC_KEY"

unset COSIGN_PRIVATE_KEY
unset COSIGN_PUBLIC_KEY

export COSIGN_PASSWORD

###############################################################################
# Cosign login
###############################################################################

log "Logging in to Harbor registry: $HARBOR_LINK"

cosign login "$HARBOR_LINK" \
    --username="$COSIGN_USER" \
    --password="$HARBOR_PASSWORD"

unset HARBOR_PASSWORD
unset COSIGN_USER

###############################################################################
# Sign and verify images
###############################################################################

sign_image() {

    local image="$1"
    local digest_var="${image}_DIGEST"
    local digest="${!digest_var}"

    local image_ref="${HARBOR_LINK}/${PROJECT}/${image}@${digest}"

    [[ -n "$digest" ]] || die "Missing digest for $image"

    log "Signing image: $image_ref"

    cosign sign \
        --key "$PRIVATE_KEY" \
        --allow-insecure-registry \
        --yes \
        "$image_ref"

    log "Verifying image: $image_ref"

    cosign verify \
        --key "$PUBLIC_KEY" \
        --allow-insecure-registry \
        "$image_ref"

    log "👍 Successfully signed and verified: $image"

}

###############################################################################
# Process all images
###############################################################################

for image in "${IMAGES[@]}"; do
    sign_image "$image"
done

###############################################################################
# Cleanup credentials
###############################################################################

unset COSIGN_PASSWORD

log "👍 All images successfully signed and verified"

###############################################################################
# Finish
###############################################################################

SIGN_SCRIPT

chmod 700 "$SIGN_SCRIPT"

log "👍 Build and push completed successfully"

log "👍 Generated files:"
log "  Signing script: $SIGN_SCRIPT"
log "  Environment:    $ENV_FILE"

log "👍 Images pushed to Harbor:"

for entry in "${IMAGES[@]}"; do
    IFS=: read -r image dockerfile tag <<< "$entry"
    log "  ${HARBOR_LINK}/${PROJECT}/${image}:${tag}"
done

log "👍 Done."
