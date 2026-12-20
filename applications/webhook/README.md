# Alertmanager webhook

This application provides a Go HTTP service for Alertmanager notifications.
It can forward alerts to Nextcloud Talk, send PGP/MIME encrypted email, and
accept Duplicati backup reports. It also exposes health and Prometheus metrics
endpoints.

## Endpoints

- `/healthz` returns service health.
- `/metrics` exposes Prometheus metrics.
- `/webhook/nextcloud` sends an Alertmanager payload to Nextcloud Talk.
- `/webhook/email` sends an encrypted email from an Alertmanager payload.
- `/webhook/duplicati` converts a Duplicati report into a notification.
- `/webhook/test` provides a test notification endpoint.

The service reads its runtime configuration from `CONFIG_FILE`, or
`./secrets/config.json` when the variable is unset. Keep secrets out of source
control and mount them through the Secrets Store CSI configuration.

## Files

- `webhook.go` contains the HTTP service and notification integrations.
- `mail.go` contains the email and PGP/MIME implementation.
- `go.mod` and `go.sum` define the Go module and dependencies.
- `dockerfile` builds a static binary and packages it in a scratch image.
- `do_podman.sh` builds and pushes a dated image to the Harbor test registry.
- `webhook.sh` applies the top-level Kubernetes YAML files.
- `10-namespace.yaml` creates the `webhook` namespace.
- `20-manifest.yaml` creates the service account, RBAC, and External Secrets
  store.
- `30-harbor-*.yaml` create Harbor credential secrets.
- `40-kyverno-rbac.yaml` grants Kyverno access to Harbor secrets.
- `helm/`, `observability/`, `secrets/`, and `test/` contain
  deployment, monitoring, secret, and test support files.

## Build and run locally

```bash
go mod download
go build -o webhook .
CONFIG_FILE=./secrets/config.json ./webhook
```

The local configuration and key files are expected under `secrets/`. See that
directory's README for the expected layout.

## Deploy

Apply the namespace and secret infrastructure:

```bash
./webhook.sh
```

Deploy the Helm chart with the chart's environment file:

```bash
cd helm
./helm_deploy.sh install webhook.env
```

See the README in each support directory for its specific inputs and
requirements.
