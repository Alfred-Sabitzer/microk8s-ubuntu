#!/usr/bin/env bash
############################################################################################
#
# Common Part for reading Harbor Information
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail
umask 077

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

# Shared curl options for authenticated Harbor API requests.
opts=(
    --silent
    --show-error
    --fail-with-body
    --connect-timeout 10
    --max-time 120
    --user "$HARBOR_USER:$HARBOR_PASSWORD"
    -H 'Content-Type: application/json'
    -H 'X-Is-Resource-Name: true'
)

# Optional override for the CA certificate.
#[[ -z ${HARBOR_CA_CERT:-} ]] || opts+=(--cacert "$HARBOR_CA_CERT")

# Send a request to a Harbor API v2.0 endpoint.
api() {
    local method=$1
    local path=$2
    shift 2

    curl "${opts[@]}" \
        -X "$method" \
        "${HARBOR_URL%/}/api/v2.0$path" \
        "$@"
}

# URL-encode a value for use in an API path.
enc() {
    jq -rn --arg x "$1" '$x | @uri'
}

# Fetch every page from a list endpoint and emit one JSON array.
list() {
    local p=$1
    local sep='?'
    local n=1
    local r count

    # Add the pagination parameters with the correct query separator.
    [[ $p != *\?* ]] || sep='&'

    while :; do
        r=$(api GET "$p${sep}page=$n&page_size=100") || return 1
        count=$(jq -er \
            'if type == "array" then length else error("not array") end' \
            <<<"$r") || return 1

        jq -c '.[]' <<<"$r"

        # Harbor returns 100 items on a full page, so continue pagination.
        ((count == 100)) || break
        ((n += 1))
    done | jq -s '.'
}

# Verify that the connected Harbor server is the supported version.
version() {
    local v

# {"auth_mode":"db_auth","banner_message":"","oidc_provider_name":"","primary_auth_mode":false,"self_registration":false}
# 'https://harbor.test.slainte.at/api/v2.0/systeminfo' \

    v=$(api GET /systeminfo | jq -er .harbor_version)
    echo "Server version: $v ${v%-*} " >&2

    [[ "${v#v}" == 2.* ]] || {
        echo "Unsupported version: $v" >&2
        return 1
    }
}
