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

# Configure the Harbor endpoint and credentials.  A password can be supplied
# through HARBOR_PASSWORD or HARBOR_ADMIN_PASSWORD; otherwise, prompt for it.
: "${HARBOR_URL:=https://harbor.test.slainte.at}"
: "${HARBOR_USER:=admin}"
: "${HARBOR_PASSWORD:=${HARBOR_ADMIN_PASSWORD}}"

if [[ -z ${HARBOR_PASSWORD:-} ]]; then
    read -rsp 'Harbor password: ' HARBOR_PASSWORD </dev/tty
    echo >&2
fi

# Shared curl options for authenticated Harbor API requests.
opts=(
    --cert /etc/containers/certs.d/harbor.test.slainte.at/client.cert
    --key /etc/containers/certs.d/harbor.test.slainte.at/client.key
    --cacert /etc/containers/certs.d/harbor.test.slainte.at/ca.crt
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

    v=$(api GET /systeminfo | jq -er .harbor_version)
    [[ ${v#v} == 2.16.0 ]] || {
        echo "Unsupported version: $v" >&2
        return 1
    }
}
