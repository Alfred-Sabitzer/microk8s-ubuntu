#!/usr/bin/env bash
set -euo pipefail
APP=${APP_URL:-http://localhost:8080}
MGMT=${MANAGEMENT_URL:-http://localhost:8081}
JAR=$(mktemp); M=$(mktemp); trap 'rm -f "$JAR" "$M"' EXIT
curl -fsS "$MGMT/healthz" | grep UP
curl -fsS "$MGMT/readyz" | grep UP
curl -fsS -c "$JAR" "$APP/api/session" | grep Europe/Vienna
curl -fsS -b "$JAR" "$APP/api/session" | grep '"requests":2'
code=$(curl -s -o /dev/null -w '%{http_code}' "$APP/api/analytics"); test "$code" = 401
curl -fsS -u "admin:${ANALYTICS_PASSWORD:?}" "$APP/api/analytics" | grep summary
sleep 1
curl -fsS "$MGMT/metrics" > "$M"
for metric in nginx_up phpfpm_up web_http_requests_total web_http_request_duration_seconds_bucket; do grep -q "^$metric" "$M"; done
if command -v promtool >/dev/null; then promtool check metrics < "$M"; fi
echo PASS
