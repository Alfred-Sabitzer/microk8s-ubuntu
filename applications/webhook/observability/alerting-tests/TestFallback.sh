#!/usr/bin/env bash
source "$(dirname "$0")/Common.sh"
require_send
post_alert WebhookFallbackTest critical true
wait_for route_seen WebhookFallbackTest webhook-failure-email
echo 'PASS: fallback receiver selected; mailbox delivery not verified'
