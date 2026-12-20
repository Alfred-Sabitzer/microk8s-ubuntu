#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
get "$PROM/-/ready" >/dev/null
query 'vector(1)' | jq -e '.status=="success" and .data.result[0].value[1]=="1"' >/dev/null
echo 'PASS: Prometheus query API'
