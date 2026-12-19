# Istio service pod monitors

This directory contains Prometheus `PodMonitor` resources and a helper script
for monitoring cert-manager, Grafana, and Istiod services.

Run `service_pod_monitors.sh` from this directory to apply the manifests.
The script deletes existing resources before reapplying them. Confirm that the
Prometheus Operator and matching labels are present in the cluster.
