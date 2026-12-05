# Duplicati

This folder contains the Kubernetes and container resources used to deploy
[Duplicati](https://duplicati.com/) on a MicroK8s cluster.

The intended deployment uses the Helm chart in [`helm/`](./helm). The YAML files
create supporting namespace, RBAC, and External Secrets resources, while
Podman builds and tags the container image.

## Contents

| File or directory | Purpose |
| --- | --- |
| `10-duplicati-namespace.yaml` | Creates the `duplicati` namespace and Pod Security labels |
| `20-duplicati_manifest.yaml` | Creates the service account, RBAC, and OpenBao-backed SecretStore |
| `30-harbor-pull.yaml` | Creates the Harbor pull-secret ExternalSecret |
| `30-harbor-cosign.yaml` | Creates the Cosign and Harbor credential ExternalSecret |
| `40-kyverno-rbac.yaml` | Allows the Kyverno service account to read the Harbor secrets |
| `dockerfile` | Builds the Vienna-timezone Duplicati image |
| `do_podman.sh` | Builds, pushes, and generates signing/deployment files |
| `duplicati.sh` | Applies or removes the top-level YAML resources |
| `helm/` | Helm chart that deploys Duplicati |
| `test.sh` | Simple Podman image build and push helper |

## Prerequisites

- MicroK8s with Helm
- access to the `sudo microk8s` commands
- Podman for local image builds
- the external-secrets and Secrets Store CSI integrations
- OpenBao credentials and the `duplicati` secret entries
- Harbor credentials for image push and pull
- a Velero S3 credential secret named with `velero-s3-credentials`
- an S3 CSI driver such as `ru.yandex.s3.csi`
- a Ceph RBD storage class for the config and temporary PVCs

The deployment also assumes Istio resources exist if Istio integration is
enabled.

## Supporting resources

Apply the namespace and secret integration before installing the Helm chart:

```sh
cd applications/duplicati

export DUPLICATI_NAMESPACE=duplicati
sudo microk8s kubectl apply -f 10-duplicati-namespace.yaml
sudo microk8s kubectl apply -f 20-duplicati_manifest.yaml
sudo microk8s kubectl apply -f 30-harbor-pull.yaml
sudo microk8s kubectl apply -f 30-harbor-cosign.yaml
sudo microk8s kubectl apply -f 40-kyverno-rbac.yaml
```

The top-level helper reapplies every YAML file in this directory:

```sh
./duplicati.sh
```

It requires `envsubst`, `sudo`, and `microk8s`. The script first deletes matching
resources and then reapplies them in filename order.

## Deploy with Helm

Render the chart and review the generated resources:

```sh
microk8s helm template duplicati applications/duplicati/helm \
  --namespace duplicati
```

From the chart directory, install or upgrade Duplicati with the helper:

```sh
cd applications/duplicati/helm
./helm_deploy.sh install duplicati.env
```

The deployment reads source-bucket credentials from the Velero namespace,
creates a secret for the S3 CSI driver in the Duplicati namespace, and
provisions:

- a config PVC at `/config`
- a temporary PVC at `/tmp`
- an existing Velero bucket as `/source`
- a Duplicati web service on port `8200`
- optional Istio, HPA, PDB, and backup configuration resources

See [`helm/README.md`](./helm/README.md) for chart values and operations.

## Build the container image

Set Harbor credentials and run the build helper:

```sh
export HARBOR_USER='<harbor-user>'
export HARBOR_PASSWORD='<harbor-password>'

cd applications/duplicati
./do_podman.sh
```

The script builds
`harbor.test.slainte.at/duplicati/duplicati:<YYYYMMDD>`, pushes it, and generates
an environment file and a Cosign signing script containing the resulting digest.
Do not commit generated environment or signing scripts containing credentials.

## Check the deployment

```sh
microk8s kubectl get pods,pvc,svc -n duplicati
microk8s helm status duplicati -n duplicati
microk8s kubectl logs -n duplicati deployment/duplicati
```

Open the service through the configured Istio host, or port-forward it locally:

```sh
microk8s kubectl port-forward -n duplicati service/duplicati 8200:8200
```

Then visit `http://127.0.0.1:8200`.

## Update or remove

```sh
# Update after changing the chart or values
cd applications/duplicati/helm
./helm_deploy.sh redeploy duplicati.env

# Inspect resources
./helm_deploy.sh check duplicati.env
./helm_deploy.sh check-all duplicati.env

# Remove the Helm release
./helm_deploy.sh delete duplicati.env
```

Deleting the Helm release does not necessarily delete the `ceph-rbd` PVCs or
the source bucket. Check the storage resources before destructive cleanup.

## Validation

```sh
helm lint applications/duplicati/helm
helm template duplicati applications/duplicati/helm --namespace duplicati

shellcheck applications/duplicati/duplicati.sh \
  applications/duplicati/do_podman.sh \
  applications/duplicati/test.sh \
  applications/duplicati/helm/helm_deploy.sh \
  applications/duplicati/helm/kexec.sh
```
