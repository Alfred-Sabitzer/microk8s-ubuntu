# Kubernetes manifest examples

This directory contains standalone Kubernetes and Istio manifest examples.
These files are not applied by the test directory's `test.sh` script.

The examples cover:

- authorization policies and network policies;
- deployments and horizontal or vertical pod autoscaling;
- persistent volume claims and pod disruption budgets;
- Prometheus `ServiceMonitor` resources; and
- Istio virtual services.

Review each manifest before use because names, namespaces, selectors, and
resource requirements are sample values and may need adjustment for a target
cluster.
