# Duplicity

This folder contains the container, Kubernetes, and Helm resources for creating
encrypted Duplicity backups over SSH/SFTP. Duplicity backs up an S3-compatible
bucket mounted into the pod and stores encrypted backup chains on a remote
SFTP server.

The active Helm chart creates a `CronJob` by default. A Deployment template is
also present for manual or interactive use, but the scheduled backup job is the
primary operating mode.

## Contents

| File or directory | Purpose |
| --- | --- |
| `10-duplicity-namespace.yaml` | Creates the `duplicity` namespace |
| `15-duplicity-storage_bucket.yaml` | Creates the source bucket claim and access resources |
| `20-duplicity-manifest.yaml` | Creates the service account and OpenBao-backed SecretStore |
| `30-duplicity-backup-credentials.yaml` | Mounts backup endpoint, username, passphrase, and GPG credentials |
| `30-duplicity-ssh.yaml` | Mounts the SSH private key, public key, and `known_hosts` |
| `30-harbor-*.yaml` | Creates Harbor pull and Cosign credential secrets |
| `30-velero-duplicity-*.yaml` | Creates the Velero namespace variants of the credential classes |
| `dockerfile` | Builds the Alpine-based Duplicity image |
| `do_podman.sh` | Builds and pushes a Podman image to Harbor |
| `duplicity.sh` | Applies or removes the top-level Kubernetes resources |
| `helm/` | Primary Helm chart and deployment helper |

## Prerequisites

- MicroK8s with Helm and the Secrets Store CSI driver
- OpenBao integration or an equivalent provider for the configured SecretProviderClasses
- the `ru.yandex.s3.csi` driver
- the `ceph-rbd` storage class
- an existing S3 bucket credential secret
- an SSH user and directory with write permission
- an Ed25519 private key and matching `known_hosts` entry
- a GPG private key and passphrase

The chart does not create Harbor, OpenBao, Velero, or Secrets Store CSI
infrastructure. Restrict namespace access and retain credentials outside Git.

## Supporting Kubernetes resources

Apply the namespace and supporting resources before installing the chart:

```sh
cd applications/duplicity

export DUPLICITY_NAMESPACE=duplicity
./duplicity.sh
```

The script requires `envsubst`, `jq`, `sudo`, and MicroK8s. It first deletes
the matching top-level resources, then applies namespace and bucket resources,
copies the Velero bucket credentials into the Duplicity namespace, and applies
the remaining resources.

Review the YAML files before running it because it also replaces resources
that match the applied manifests.

## Deploy with Helm

Render and review the chart first:

```sh
helm lint applications/duplicity/helm
helm template duplicity applications/duplicity/helm \
  --namespace duplicity
```

Install the chart with the repository helper:

```sh
cd applications/duplicity/helm
./helm_deploy.sh install duplicity.env
```

See [`helm/README.md`](./helm/README.md) for chart values, credentials, and
operations.

## Build the container image

Set Harbor credentials and run the build helper:

```sh
export HARBOR_USER='<harbor-user>'
export HARBOR_PASSWORD='<harbor-password>'

cd applications/duplicity
./do_podman.sh
```

The script tags and pushes
`harbor.test.slainte.at/duplicity/duplicity:<YYYYMMDD>` and generates signing
and environment files for the image digest.

## Credentials

The `duplicity-backup-credentials` SecretProviderClass expects these OpenBao
objects:

| Mounted file | Purpose |
| --- | --- |
| `url` | SSH server hostname |
| `username` | SSH/SFTP user |
| `password` | Duplicity passphrase |
| `gpg.private_key.asc` | Optional GPG private key import |
| `gpg.public.asc` | Optional GPG public key |

The `duplicity-ssh` SecretProviderClass requires:

| Mounted file | Purpose |
| --- | --- |
| `id_ed25519` | SSH private key |
| `known_hosts` | Verified server host key(s) |

Do not commit credentials or private keys. The SSH private key is mounted with
mode `0400`, and strict host-key checking is enabled. The known-host entry must
match the configured SSH host.

## Operations

Inspect the release:

```sh
microk8s kubectl get cronjob,jobs,pods,pvc -n duplicity
microk8s helm status duplicity -n duplicity
```

Start a manual run:

```sh
microk8s kubectl create job --from=cronjob/duplicity \
  -n duplicity duplicity-manual
```

View a run:

```sh
microk8s kubectl logs -n duplicity job/duplicity-manual
```

Stopping or deleting a Job never deletes remote backup history. Removing the
temporary cache or the cache PVC does not remove Duplicity sets on the SSH
server.

## Restore

Restore on a trusted machine that has the passphrase and the same SSH
credentials:

```sh
PASSPHRASE='<passphrase>' duplicity restore \
  sftp://<user>@<host>/<remote-path> /restore/target
```

Use `--time` before the target to select a point in time. Keep the passphrase
outside the Kubernetes cluster; it is required to decrypt the backup.

## Validation

```sh
helm lint applications/duplicity/helm
helm template test applications/duplicity/helm
python3 -m unittest discover -s applications/duplicity/archive -p 'test_*.py'
shellcheck applications/duplicity/do_podman.sh \
  applications/duplicity/helm/helm_deploy.sh
```
