#!/usr/bin/env bash
set -euo pipefail
: "${CNPG_CHART_VERSION:?Set CNPG_CHART_VERSION to a supported chart version}"
microk8s helm3 repo add cnpg https://cloudnative-pg.github.io/charts --force-update
microk8s helm3 repo update
microk8s helm3 upgrade --install cnpg cnpg/cloudnative-pg --namespace cnpg-system --create-namespace --version "$CNPG_CHART_VERSION" --wait --timeout 5m
microk8s kubectl wait --for=condition=Established crd/clusters.postgresql.cnpg.io --timeout=120s
