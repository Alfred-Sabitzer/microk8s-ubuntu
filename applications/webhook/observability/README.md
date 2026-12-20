# Webhook observability

This directory configures the `observability` namespace and the Alertmanager,
Prometheus, and Blackbox Exporter resources used to monitor the webhook.

## Files

- `10_observability_manifest.yaml` creates the service account, RBAC, and
  External Secrets `SecretStore`.
- `20_alertmanager-smtp.yaml` creates the `alertmanager-smtp` External Secret.
- `20-grafana-*.yaml` create Grafana credentials.
- `BlackBoxExporter.sh` deploys the Blackbox Exporter.
- `CheckAlerts.sh` checks the current Prometheus alert rules.
- `observability.sh` applies the top-level YAML files, applies the resources in
  `alerts/`, waits for the SMTP secret, and connects the Alertmanager custom
  resource to the webhook Alertmanager configuration.
- `community_load.sh` replaces the community Prometheus rules in
  `community/`.

The `alerts/` directory contains the Alertmanager configuration and webhook
Prometheus rules. `alerting-tests/` contains live-cluster checks.
`community/` contains additional community-maintained Prometheus rules.
`rules/` is reserved for generated or locally maintained rule files.

## Run

```bash
./observability.sh
```

The script requires `envsubst`, `sudo`, and `microk8s`. It defaults to the
`observability` namespace and applies only YAML files directly in this
directory before processing `alerts/`.

Review the service URLs and SMTP values in the YAML files before using this
configuration in another environment.
