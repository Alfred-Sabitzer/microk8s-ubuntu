#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/HarborCommon.sh"
version; api GET /configurations | jq -e 'type=="object"' >/dev/null; list /projects | jq -e 'type=="array"' >/dev/null; echo OK
