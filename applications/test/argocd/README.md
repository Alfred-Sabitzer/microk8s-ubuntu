# Argo CD examples

This directory contains example Argo CD resources for deploying a Helm chart
from an OCI registry together with environment-specific values from a Git
repository.

## Files

- `application.yaml` defines a single `Application` for the `my-service-prod`
  environment.
- `applicationset.yaml` defines an `ApplicationSet` that combines a Git file
  generator with a list of environments.

Both examples assume that:

- the OCI chart is available at `oci://ghcr.io/deine-org/charts`;
- the values repository is reachable from the configured Git URL; and
- the chart and values paths are present in those repositories.

The manifests contain placeholder repository URLs and names. Review and replace
them before applying them to an Argo CD instance. The `ApplicationSet` also
expects `apps/*/config.json` files with `appName`, `chartVersion`, and an
`environments` list.
