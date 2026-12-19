# Dummy Helm chart

This Helm chart deploys a minimal test container from the Harbor test registry.
It is intended for validating deployment, image pull, security, and Helm
release behavior without relying on a production application.

## Files

- `Chart.yaml` defines the chart metadata.
- `values.yaml` contains the default deployment configuration.
- `templates/` contains the Kubernetes resource templates.
- `dummy.env` provides the release name, namespace, image, and digest.
- `helm_deploy.sh` installs, checks, or removes the release.
- `do.sh`, `do_test_docker.sh`, and `do_test_podman.sh` contain container
  build and test workflows.
- `dummy.sh` contains a small test helper.
- `dockerfile` defines the container image.

## Deploy

The helper script reads an environment file and uses `microk8s.helm` through
`sudo`. The default environment file is `dummy.env`.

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

