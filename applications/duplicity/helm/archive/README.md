# Archived Duplicity CronJob

This directory contains the former standalone Duplicity CronJob manifest.
It is not the active Helm deployment.

[`cron-backup.yaml`](./cron-backup.yaml) demonstrates a scheduled backup with:

- an image pinned by digest;
- an 18:00 UTC-style schedule;
- a separate Duplicity credential provider;
- a separate SSH credential provider;
- a dedicated Duplicity PVC;
- the S3 source bucket PVC;
- restricted pod security settings.

The manifest uses environment placeholders such as `${NAMESPACE}` and
`${DUPLICITY_BUCKET_NAME}` and must be rendered or env-substituted before
applying it.

Prefer the chart in the parent [`helm/`](../) directory for new deployments.
The chart is easier to configure and keeps image, schedule, retention, storage,
network policy, and credential values in a single values file.

## Legacy variables

| Variable | Used for |
| --- | --- |
| `NAMESPACE` | CronJob and workload namespace |
| `DUPLICITY_BUCKET_NAME` | Existing source bucket PVC |

Before changing or reusing this manifest, review it against the active chart
and the current SecretProviderClasses. Credential names and mount paths may
have changed.
