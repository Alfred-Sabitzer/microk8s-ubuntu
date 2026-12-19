# Webhook tests

This directory contains scripts and payloads for testing the webhook service.

- `test-webhooks.sh` sends health, metrics, Alertmanager, email, Nextcloud, and
  Duplicati requests to a base URL.
- `test-webhooks-service.sh` resolves the webhook Kubernetes Service and
  invokes `test-webhooks.sh` against its cluster IP.
- `go.sh` builds the Go module with static Linux settings.
- `test.json` is a sample Duplicati backup report payload.

Run the HTTP tests against a local service:

```bash
./test-webhooks.sh http://127.0.0.1:8080
```

Run them through a Kubernetes Service:

```bash
./test-webhooks-service.sh webhook webhook
```

The service test accepts the namespace and service name as optional arguments.
It requires `sudo microk8s kubectl` or `kubectl`.
