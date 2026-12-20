# Webhook alert configuration

This directory contains example Alertmanager configuration and Prometheus rule
files for the webhook application.

- `AlertmanagerConfig.yaml` defines the webhook, Nextcloud, and SMTP fallback
  receivers. It routes critical alerts to the webhook and uses the fallback
  email receiver when the `fallback=true` matcher is present.
- `PrometheusRule-Alertmanager.yaml` contains Alertmanager health rules.
- `PrometheusRule-Examples.yaml` contains example alert rules.
- `PrometheusRule-Webhook.yaml` contains webhook availability and delivery
  rules.
- `Probe-Webhook.yaml` defines the Blackbox probe for the webhook endpoint.

The files are applied by `../observability.sh`. They contain environment-
specific service URLs and reference the `alertmanager-smtp` secret. Review
those values before applying them to another cluster. Do not commit real SMTP
passwords or other credentials.
