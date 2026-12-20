#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
query 'probe_success{job="webhook"}' | jq -e '.data.result | length>0 and all(.[]; .value[1]=="1")' >/dev/null
echo 'PASS: webhook blackbox probes healthy'
