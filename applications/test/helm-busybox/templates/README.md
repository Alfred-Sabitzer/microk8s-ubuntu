# Busybox chart templates

This directory contains the Helm templates rendered by the Busybox chart.

- `busybox.yaml` renders the test Deployment.
- `_helpers.tpl` defines naming, label, annotation, and selector helpers.
- `PersistentVolumeClaim.yaml` renders the optional data PVC.
- `ServiceMonitor.yaml` renders the optional Prometheus Operator
  `ServiceMonitor`.

The templates are controlled by `../values.yaml`. Deployment, persistence,
metrics, and ServiceMonitor resources are enabled or disabled through the
corresponding values.
