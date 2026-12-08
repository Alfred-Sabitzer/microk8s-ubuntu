#!/bin/sh

set -u

base_url=${1:-http://127.0.0.1:8080}
base_url=${base_url%/}
status=0

payload='{
  "status": "firing",
  "commonLabels": {
    "alertname": "WebhookTest",
    "severity": "critical"
  },
  "alerts": [
    {
      "status": "firing",
      "labels": {
        "alertname": "WebhookTest",
        "instance": "localhost"
      },
      "annotations": {
        "summary": "Test alert from test-webhooks.sh",
        "description": "Test delivery to the configured webhook integrations."
      },
      "startsAt": "2026-12-07T15:00:00Z"
    }
  ]
}'

post_webhook() {
  endpoint=$1
  printf 'Testing %s%s\n' "$base_url" "$endpoint"
  if curl --silent --show-error --fail \
    --header 'Content-Type: application/json' \
    --data "$payload" \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url$endpoint"; then
    :
  else
    status=1
  fi
}


check_healthz() {
  printf 'Testing %s/healthz\n' "$base_url"
  if curl --silent --show-error --fail \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url/healthz"; then
    :
  else
    status=1
  fi
}

check_metrics() {
  printf 'Testing %s/metrics\n' "$base_url"
  if curl --silent --show-error --fail \
    --write-out '\nHTTP %{http_code}\n' \
    "$base_url/metrics"; then
    :
  else
    status=1
  fi
}

#check_healthz
#post_webhook /webhook/nextcloud
#post_webhook /webhook/email
post_webhook /webhook/test
#check_metrics

exit "$status"
