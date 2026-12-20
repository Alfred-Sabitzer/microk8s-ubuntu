#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
require_send
for severity in critical high medium low; do
  name="TestSeverity_${severity}"
  post_alert "$name" "$severity"
  wait_for route_seen "$name" webhook
  echo "PASS: $severity routed to webhook"
done
echo 'Delivery and repeat intervals not verified'
