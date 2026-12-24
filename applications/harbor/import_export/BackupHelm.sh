#!/usr/bin/env bash
set -euo pipefail
umask 077
out=${1:-helm-backup}; mkdir "$out"; ns=${HARBOR_NAMESPACE:-harbor}; release=${HARBOR_RELEASE:-harbor}
microk8s helm3 get values "$release" -n "$ns" -o yaml > "$out/values.yaml"
microk8s helm3 get manifest "$release" -n "$ns" > "$out/manifest.yaml"
microk8s helm3 list -n "$ns" -o json > "$out/releases.json"
microk8s kubectl get pvc -n "$ns" -o yaml > "$out/pvc.yaml"
