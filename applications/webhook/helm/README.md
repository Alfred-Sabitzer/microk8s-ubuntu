# Webhook Helm chart

This chart deploys the Alertmanager webhook application in the `webhook`
namespace. It creates a Deployment, ClusterIP Service, NetworkPolicy,
ServiceMonitor, and Secrets Store CSI `SecretProviderClass`.

## Prerequisites

- MicroK8s Helm
- the `webhook` namespace and service account
- a Harbor pull secret named `harbor-pull`
- the Secrets Store CSI driver and an OpenBao role named `webhook-role`
- the Prometheus Operator for the `ServiceMonitor`

The chart mounts secret files at `/app/webhook/secrets` through the
`SecretProviderClass`. The provider expects `config.json`, PGP public/private
keys, and a `notes` object from OpenBao.

## Deploy

Use the helper script and environment file:

```bash
./helm_deploy.sh install webhook.env
```

Supported actions are `install`, `redeploy`, `delete`, `check`, and
`check-all`. The environment file supplies the image registry, project,
repository, tag, and digest.

The chart defaults to:

- namespace `webhook`
- release `webhook`
- service port `8080`
- image `harbor.test.slainte.at/webhook/webhook`
- pull secret `harbor-pull`

Override values through a local Helm values file or by editing the environment
file before deployment. Do not store credentials in `values.yaml`.

## Resources

- `Deployment` with health, readiness, and startup probes
- `Service` on port `8080`
- ingress `NetworkPolicy`
- Prometheus `ServiceMonitor`
- `SecretProviderClass` for OpenBao-backed runtime secrets

The Deployment uses a memory-backed `/tmp` volume and a read-only CSI secret
volume. It runs with a restricted container security context.
