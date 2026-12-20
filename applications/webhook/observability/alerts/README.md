# Alertmanager configuration examples

This directory contains example Alertmanager configuration and Prometheus rule
files for the webhook application.

- `alertmanager.yaml` is an example Alertmanager configuration. It defines
  native SMTP fallback, normal webhook routing, and Nextcloud Talk routing.
- `webhooks_alerts.yaml` contains webhook self-monitoring rules and example
  Prometheus rules for availability and severity.

The files contain placeholder hostnames, credentials, URLs, and recipient
addresses. Replace them with environment-specific values before use. Do not
commit real SMTP passwords or other credentials.
