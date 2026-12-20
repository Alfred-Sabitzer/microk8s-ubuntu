# Observability rules

This directory is reserved for generated or locally maintained Prometheus
rule files that are not part of the webhook-specific or community rule sets.

Keep rule manifests here when they need to be kept separate from the files in
`../alerts/` and `../community/`. Apply and validate them explicitly; the
current observability scripts do not automatically process this directory.
