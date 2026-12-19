# Test applications

This directory contains Kubernetes manifests and Helm charts used to exercise
Harbor, External Secrets, Kyverno, Istio, and MicroK8s on the test cluster.

## Contents

- `10-namespace.yaml` creates the `test` namespace with Istio ambient and Pod
  Security admission labels.
- `20-manifest.yaml` creates a service account, RBAC rules, and an External
  Secrets `SecretStore`.
- `30-harbor-cosign.yaml` creates the External Secret for Harbor signing
  credentials.
- `30-harbor-pull.yaml` creates the External Secret for the Harbor pull secret.
- `40-kyverno-rbac.yaml` grants the Kyverno admission controller access to the
  Harbor secrets.
- `test.sh` applies all top-level YAML files in filename order.
- `argocd/` contains example Argo CD `Application` and `ApplicationSet`
  manifests.
- `helm-busybox/` and `helm-dummy/` contain standalone Helm charts and helper
  scripts.
- `junk/` contains Kubernetes resource examples that are not applied by
  `test.sh`.

## Apply the test resources

Run the installer from this directory:

```bash
./test.sh
```

The script requires `envsubst`, `sudo`, and `microk8s`. It deletes existing
resources from each top-level YAML file before applying the files in sorted
order. Set `TEST_NAMESPACE` to change the namespace used by `envsubst`;
`test` is the default.

The script intentionally processes only YAML files directly inside this
directory. It does not recurse into `argocd/`, `helm-busybox/`,
`helm-dummy/`, or `junk/`.

