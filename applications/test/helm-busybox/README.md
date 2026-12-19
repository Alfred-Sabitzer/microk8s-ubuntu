# Busybox Helm chart

This Helm chart deploys a Busybox container from the Harbor test registry. The
container runs a loop that prints the current date and can be used to verify
pod startup, image pulls, security settings, storage, and monitoring.

## Files

- `Chart.yaml` defines the chart metadata.
- `values.yaml` contains the default deployment configuration.
- `templates/` contains the Kubernetes resource templates.
- `helm-busybox.env` provides the release name, namespace, image, and digest.
- `helm_deploy.sh` installs, checks, or removes the release.
- `do_podman.sh` builds and pushes an image and generates a signing script and
  environment file.
- `dockerfile` defines the container image.

## Deploy

The helper script reads an environment file and uses `microk8s.helm` through
`sudo`. The default environment file is `helm-busybox.env`.

```bash
./helm_deploy.sh install
./helm_deploy.sh check
./helm_deploy.sh delete
```

To use another environment file:

```bash
./helm_deploy.sh install path/to/environment.env
```

Supported actions are `install`, `redeploy`, `delete`, `check`, and
`check-all`. The chart defaults to the `test` namespace and `test` release,
but the environment file can override `TARGET_NAMESPACE` and `RELEASE_NAME`.

