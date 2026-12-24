#!/usr/bin/env bash
set -euo pipefail
umask 077
: "${HARBOR_URL:?Set HARBOR_URL}"
: "${HARBOR_USER:=admin}"
if [[ -z ${HARBOR_PASSWORD:-} ]]; then read -rsp 'Harbor password: ' HARBOR_PASSWORD </dev/tty; echo >&2; fi
opts=(--silent --show-error --fail-with-body --connect-timeout 10 --max-time 120 --user "$HARBOR_USER:$HARBOR_PASSWORD" -H 'Content-Type: application/json' -H 'X-Is-Resource-Name: true')
[[ -z ${HARBOR_CA_CERT:-} ]] || opts+=(--cacert "$HARBOR_CA_CERT")
api(){ local method=$1 path=$2; shift 2; curl "${opts[@]}" -X "$method" "${HARBOR_URL%/}/api/v2.0$path" "$@"; }
enc(){ jq -rn --arg x "$1" '$x|@uri'; }
list(){ local p=$1 sep='?' n=1 r count; [[ $p != *\?* ]] || sep='&'; while :; do r=$(api GET "$p${sep}page=$n&page_size=100") || return 1; count=$(jq -er 'if type=="array" then length else error("not array") end' <<<"$r") || return 1; jq -c '.[]' <<<"$r"; ((count==100)) || break; ((n+=1)); done | jq -s '.'; }
version(){ local v; v=$(api GET /systeminfo | jq -er .harbor_version); [[ ${v#v} == 2.16.0 ]] || { echo "Unsupported version: $v" >&2; return 1; }; }
