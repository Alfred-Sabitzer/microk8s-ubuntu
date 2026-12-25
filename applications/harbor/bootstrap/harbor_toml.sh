#!/usr/bin/env bash
############################################################################################
#
# Repo configuration for pull requests
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition
set -euo pipefail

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
export HARBOR_URL="http://${HARBOR_LINK}"
export HARBOR_PASSWORD=$(sudo microk8s kubectl get secrets -n harbor secretadminpassword -o jsonpath='{.data.password}' | base64 -d)
export HARBOR_USER=$(sudo microk8s kubectl get secrets -n harbor secretadminpassword -o jsonpath='{.data.username}' | base64 -d)

HARBOR_URL="${HARBOR_URL%/}"
CERTS_DIR="/var/snap/microk8s/current/args/certs.d"
BACKUP_DIR="/var/backups/microk8s/registry-mirrors/$(date +%Y%m%d-%H%M%S)"
HARBOR_CA="${HARBOR_CA:-}"

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

if [[ "${EUID}" -ne 0 ]]; then
    echo "Please run this script as root."
    exit 1
fi

if [[ ! -d "${CERTS_DIR}" ]]; then
    log "ERROR: MicroK8s certs.d directory not found."
    exit 1
fi

if [[ -n "${HARBOR_CA}" && ! -r "${HARBOR_CA}" ]]; then
    log "ERROR: CA certificate not readable."
    exit 1
fi

mkdir -p "${BACKUP_DIR}"
# # save everthing
# cp -a "${CERTS_DIR}/." "${BACKUP_DIR}/"
# # cleanup
# find "${CERTS_DIR}" -mindepth 1 -delete

create_mirror() {

    local registry="$1"
    local upstream="$2"
    local project="$3"

    local directory="${CERTS_DIR}/${registry}"
    local config="${directory}/hosts.toml"
    local mirror="${HARBOR_URL}/v2/${project}"
    local tmp

    log "Configuring registry: ${registry}"
    log "Mirror:   ${mirror}"
    log "Fallback: ${upstream}"

    mkdir -p "${directory}"

    if [[ -f "${config}" ]]; then
        mkdir -p "${BACKUP_DIR}/${registry}"
        cp -a "${config}" \
            "${BACKUP_DIR}/${registry}/hosts.toml"
    else
        mkdir -p "${BACKUP_DIR}/${registry}"
        touch "${BACKUP_DIR}/${registry}/.new"
    fi

    tmp=$(mktemp "${directory}/hosts.toml.XXXXXX")

    cat > "${tmp}" <<EOF
server = "${upstream}"

[host."${mirror}"]
  capabilities = ["pull", "resolve"]
  override_path = true
  skip_verify = false
EOF

    if [[ -n "${HARBOR_CA}" ]]; then
        printf '  ca = "%s"\n' "${HARBOR_CA}" \
            >> "${tmp}"
    fi

    chmod 644 "${tmp}"
    mv "${tmp}" "${config}"

    log "Created ${config}"
}

MIRROR_CONFIGS=(
    "docker.io|https://registry-1.docker.io|docker.io"
    "ghcr.io|https://ghcr.io|ghcr.io"
    "registry.k8s.io|https://registry.k8s.io|registry.k8s.io"
    "hub.docker.com|https://hub.docker.com|hub.docker.com"
    "hub.docker.com|https://registry-1.docker.io|hub.docker.com"
    "quay.io|https://quay.io|quay.io"
    "registry.gitlab.com|https://registry.gitlab.com|registry.gitlab.com"
)

for mirror_config in "${MIRROR_CONFIGS[@]}"; do
    IFS='|' read -r registry upstream project <<< "${mirror_config}"
    create_mirror "${registry}" "${upstream}" "${project}"
done

log "Checking containerd configuration"

grep -n "config_path" \
    /var/snap/microk8s/current/args/containerd-template.toml \
    || log "WARNING: Check containerd config_path"

log "Registry mirror configuration completed."
log "Backup directory: ${BACKUP_DIR}"

if [[ "${RESTART_CONTAINERD:-false}" == "true" ]]; then
    log "Restarting containerd"
    snap restart microk8s.daemon-containerd
fi

log "Done."