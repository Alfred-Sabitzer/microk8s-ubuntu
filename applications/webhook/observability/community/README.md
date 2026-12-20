# Community Prometheus rules

This directory contains PrometheusRule manifests downloaded from the
`awesome-prometheus-alerts` project. The files cover Velero, Blackbox Exporter,
Istio, Kubernetes, cert-manager, Kyverno, Ceph, Thanos, and Loki.

The manifests are labeled for the `kube-prom-stack` release and are installed
in the `observability` namespace. Run the loader from the observability
directory:

```bash
./community_load.sh
```

The loader deletes and reapplies all YAML files in this directory. It requires
`envsubst`, `sudo`, and `microk8s`.

The YAML files are generated or maintained independently of the webhook
application. Review upstream rule changes before updating or applying them.
