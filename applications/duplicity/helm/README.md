# Duplicity Helm chart

This chart deploys an encrypted Duplicity backup workload for an S3-compatible
source bucket. It creates a scheduled `CronJob`, an optional `Deployment`, a
cache PVC, static source-bucket storage, and network isolation.

The backup script:

1. imports SSH and GPG credentials from CSI-mounted Secrets;
2. mounts the source bucket at `/mnt/source`;
3. performs an incremental backup to an SFTP destination;
4. verifies the backup collection;
5. removes backup chains older than the configured retention.

## Prerequisites

- the `duplicity` namespace and SecretProviderClasses
- the Secrets Store CSI driver
- the `ru.yandex.s3.csi` driver
- the `ceph-rbd` storage class
- a source bucket credential secret
- a Harbor pull secret named `harbor-pull`
- SSH and GPG credentials in OpenBao or an equivalent provider

The chart mounts credentials through:

- `credentials.backupSecretProviderClass`
- `credentials.sshSecretProviderClass`

## Render and install

```sh
helm lint applications/duplicity/helm
helm template duplicity applications/duplicity/helm \
  --namespace duplicity
```

Using the repository environment helper:

```sh
cd applications/duplicity/helm
./helm_deploy.sh install duplicity.env
```

Or install directly:

```sh
microk8s helm upgrade --install duplicity applications/duplicity/helm \
  --namespace duplicity \
  --create-namespace \
  --set backup.bucket=my-velero-bucket \
  --set backup.namespace=velero
```

## Main values

| Value | Default | Purpose |
| --- | --- | --- |
| `cronJob.enabled` | `true` | Create the scheduled backup |
| `cronJob.schedule` | `0 2 * * *` | Cron schedule |
| `cronJob.timeZone` | `Etc/UTC` | Kubernetes CronJob timezone |
| `cronJob.concurrencyPolicy` | `Forbid` | Prevent overlapping jobs |
| `deployment.enabled` | `true` | Create an interactive Deployment |
| `backup.bucket` | `test-velero` | Source PVC and bucket name |
| `backup.namespace` | `velero` | Namespace containing the bucket credential secret |
| `backup.pvcStorage` | `1Gi` | Source PV/PVC capacity metadata |
| `backup.retention` | `1M` | Remove backup chains older than this interval |
| `mounts.source` | `/mnt/source` | Source bucket mount path |
| `mounts.temporary` | `/tmp` | Temporary mount backed by memory |
| `cachePvc.storageClassName` | `ceph-rbd` | Cache PVC storage class |
| `cachePvc.size` | `10Gi` | Cache PVC size |
| `credentials.backupSecretProviderClass` | `duplicity-backup-credentials` | Backup credential provider |
| `credentials.sshSecretProviderClass` | `duplicity-ssh` | SSH credential provider |
| `networkPolicy.enabled` | `true` | Restrict workload network access |
| `networkPolicy.sshCidrs` | `192.168.0.10/32` | Allowed SSH destination CIDR |
| `networkPolicy.sshPort` | `22` | Allowed SSH destination port |
| `image.digest` | empty | Optional digest; takes precedence over the tag |

Create a local values override for environment-specific settings:

```yaml
# duplicity-values.yaml
backup:
  bucket: my-backup-bucket
  namespace: velero
  retention: 2W

cronJob:
  schedule: "30 1 * * *"

networkPolicy:
  sshCidrs:
    - 203.0.113.10/32

image:
  registry: harbor.example.test
  project: operations
  repository: duplicity
  tag: "20261205"
```

Deploy the override:

```sh
microk8s helm upgrade --install duplicity . \
  --namespace duplicity \
  --create-namespace \
  --values duplicity-values.yaml
```

## Credentials

The `duplicity-backup-credentials` SecretProviderClass should expose:

| Object | Purpose |
| --- | --- |
| `url` | SFTP/SSH hostname |
| `username` | SSH account |
| `password` | Duplicity passphrase |
| `gpg.private_key.asc` | GPG private key |
| `gpg.public.asc` | GPG public key |

The `duplicity-ssh` SecretProviderClass should expose:

| Object | Purpose |
| --- | --- |
| `id_ed25519` | SSH private key |
| `id_ed25519.pub` | SSH public key |
| `known_hosts` | Verified server host keys |

Do not commit private keys or passphrases. The credential files are mounted
read-only by the pod.

## Operations

```sh
# Inspect the release
./helm_deploy.sh check duplicity.env
./helm_deploy.sh check-all duplicity.env

# Open a shell in the workload
./kexec.sh

# Run a backup job manually
sudo microk8s kubectl create job --from=cronjob/duplicity \
  -n duplicity duplicity-manual

# View the job
sudo microk8s kubectl logs -n duplicity job/duplicity-manual

# Remove the release
./helm_deploy.sh delete duplicity.env
```

The chart's cache and source PVCs may remain after Helm uninstall depending on
storage reclaim and ownership behavior. Verify storage resources before
deletion.

## Backup script actions

The backup ConfigMap mounts `backup.sh` at `/usr/local/bin/backup.sh`:

| Action | Result |
| --- | --- |
| `backup` | Creates or updates the incremental backup |
| `check` | Shows collection status and verifies source data |
| `keep` | Removes data older than `RETENTION` and cleans up |
| `all` | Runs backup, check, and keep in sequence |
| `delete-all-on-target` | Deletes the remote target contents and local archive cache |

Treat `delete-all-on-target` as destructive and run it only with a verified
backup location and an explicit maintenance window.
