# Webhook observability

This directory configures the observability namespace and the Alertmanager,
Prometheus, and Blackbox Exporter resources used to monitor the webhook.

## Files

- `10_observability_manifest.yaml` creates the service account, RBAC, and
  External Secrets `SecretStore`.
- `20_alertmanager-smtp.yaml` creates the `alertmanager-smtp` External Secret.
- `observability.sh` applies the YAML files, creates a Blackbox Exporter
  deployment and service, creates webhook availability rules, and upgrades the
  `kube-prom-stack` Helm release.

The script reads SMTP credentials from the generated `alertmanager-smtp`
secret, writes a temporary Alertmanager configuration to
`/tmp/alertmanager-config.yaml`, and reuses the existing kube-prometheus-stack
chart version.

## Run

```bash
./observability.sh
```

The script requires `envsubst`, `sudo`, `microk8s`, and `jq`. It defaults to
the `observability` namespace and applies only YAML files directly in this
directory.

The generated configuration routes webhook alerts to the webhook service and
uses native email as a fallback for unavailable webhook alerts. Review the
hard-coded service URLs and recipient address in `observability.sh` before
running it in another environment.
