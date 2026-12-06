# Duplicati Helm chart

This chart deploys Duplicati as a Kubernetes `Deployment` and exposes it with
a `ClusterIP` service. It also creates the Duplicati config and temporary PVCs,
mounts an existing S3-backed source bucket, and can configure Istio access.

## Prerequisites

- MicroK8s Helm
- the `duplicati` namespace and External Secrets resources
- the `ceph-rbd` storage class
- the `ru.yandex.s3.csi` driver
- a Harbor pull secret named `harbor-pull`
- a `duplicati-sa` service account
- a source bucket secret and matching PersistentVolume/PVC

The chart expects Duplicati web and settings secrets to exist:

- `duplicati-webservice-password`
- `settings-encryption-key`

Set the web password and encryption key through a secure secret-management
workflow; do not place plaintext values in `values.yaml`.

## Install

Lint and render the chart:

```sh
helm lint applications/duplicati/helm
helm template duplicati applications/duplicati/helm \
  --namespace duplicati
```

For this repository's environment, use the helper script:

```sh
cd applications/duplicati/helm
./helm_deploy.sh install duplicati.env
```

The helper reads environment variables from `duplicati.env`, retrieves the
Velero S3 credentials, creates the bucket secret, and runs
`helm upgrade --install`.

## Main values

| Value | Default | Purpose |
| --- | --- | --- |
| `replicaCount` | `1` | Initial Deployment replica count |
| `image.registry` | `harbor.test.slainte.at` | Container registry |
| `image.project` | `duplicati` | Registry project |
| `image.repository` | `duplicati` | Image repository |
| `image.tag` | `20261121` | Image tag |
| `image.digest` | empty | Optional digest; takes precedence over the tag |
| `image.pullSecrets` | `harbor-pull` | Image pull secret |
| `service.port` | `8200` | Duplicati web service port |
| `persistence.config.enabled` | `true` | Mount the Duplicati config PVC |
| `persistence.config.storageClassName` | `ceph-rbd` | Config storage class |
| `persistence.config.size` | `10Gi` | Config PVC capacity |
| `persistence.temp.enabled` | `true` | Mount the temporary `/tmp` PVC |
| `persistence.temp.storageClassName` | `ceph-rbd` | Temporary storage class |
| `persistence.temp.size` | `20Gi` | Temporary PVC capacity |
| `persistence.source.enabled` | `true` | Mount an existing S3 bucket |
| `persistence.source.bucketName` | `velero-bucket-name` | Bucket secret, PV, and PVC name |
| `istio.enabled` | `false` | Create an Istio VirtualService |
| `istio.gateway` | `istio-gateways/slainte-at` | Istio gateway |
| `istio.host` | `duplicati.test.slainte.at` | Public Duplicati hostname |
| `autoscaling.enabled` | `false` | Create an HPA instead of a fixed replica count |

Override values in a local file rather than editing `duplicati.env` or
`values.yaml` with cluster-specific secrets:

```yaml
# duplicati-values.yaml
image:
  tag: "20261205"
  digest: "sha256:44817a49dcd868f9b27abcd766de37676015e6eeed60f65f364394a02888"

persistence:
  source:
    bucketName: my-existing-velero-bucket

istio:
  enabled: true
  host: duplicati.example.test
```

Deploy an override:

```sh
sudo microk8s helm upgrade --install duplicati . \
  --namespace duplicati \
  --create-namespace \
  --values duplicati-values.yaml
```

## Resources

The chart creates or controls the following resources:

- `Deployment` for Duplicati
- `Service` on port `8200`
- config and temporary PVCs
- an S3 `PersistentVolume` and `PersistentVolumeClaim` for the source bucket
- Duplicati web-password and settings-encryption secrets
- optional HPA and PodDisruptionBudget
- optional Istio `VirtualService`
- scheduled Duplicati backup resources when enabled by the chart templates

## Operations

```sh
# List and inspect the release
./helm_deploy.sh check duplicati.env
./helm_deploy.sh check-all duplicati.env

# Open a shell in the Duplicati container
./kexec.sh

# Follow application logs
sudo microk8s kubectl logs -n duplicati deployment/duplicati

# Remove the release
./helm_deploy.sh delete duplicati.env
```

The chart mounts data in these locations:

| Mount | Purpose |
| --- | --- |
| `/config` | Duplicati configuration and database |
| `/tmp` | Temporary backup data |
| `/source` | Existing source bucket |
| `/run` | Memory-backed runtime directory |

Deleting the release may retain PVC data according to the storage class and
reclaim policy. Back up the config and source bucket before deleting storage.
