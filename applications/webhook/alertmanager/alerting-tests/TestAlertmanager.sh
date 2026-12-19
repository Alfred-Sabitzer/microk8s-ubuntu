#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
get "$AM/-/ready" >/dev/null
get "$AM/api/v2/status" | jq -e '.config.original | length > 0' >/dev/null
get "$AM/api/v2/receivers" | jq -e 'any(.[]; .name=="webhook" or (.name|endswith("/webhook"))) and any(.[]; .name=="webhook-failure-email" or (.name|endswith("/webhook-failure-email")))' >/dev/null
get "$AM/metrics" | grep -E '^alertmanager_config_last_reload_successful 1(\.0)?$' >/dev/null
echo 'PASS: Alertmanager ready, receivers present, config loaded'
