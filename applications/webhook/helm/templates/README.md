# Webhook chart templates

This directory contains the Helm templates rendered by the webhook chart.

- `deployment.yaml` renders the webhook Deployment and mounts runtime secrets.
- `service.yaml` renders the ClusterIP Service.
- `networkpolicy.yaml` renders ingress network policy rules.
- `servicemonitor.yaml` renders the Prometheus Operator ServiceMonitor.
- `webhook.yaml` renders the OpenBao-backed `SecretProviderClass`.
- `_helpers.tpl` defines chart names and labels.

The templates use values from `../values.yaml` and environment overrides
supplied by `../helm_deploy.sh`.
