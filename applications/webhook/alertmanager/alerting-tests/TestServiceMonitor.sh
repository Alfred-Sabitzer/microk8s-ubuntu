#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
query 'up{job="alertmanager-webhook"}' | jq -e '.data.result | length>0 and all(.[]; .value[1]=="1")' >/dev/null
echo 'PASS: webhook scrape targets healthy'
