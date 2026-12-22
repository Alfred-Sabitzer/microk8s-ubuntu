#!/usr/bin/env bash
set -euo pipefail
NS=${NAMESPACE:-web}
RELEASE=${RELEASE:-web}
k(){ microk8s kubectl -n "$NS" "$@"; }
k wait --for=condition=Ready "cluster/$RELEASE-pg" --timeout=300s
k get cluster "$RELEASE-pg"
k get svc "$RELEASE-pg-rw"
k get secret "$RELEASE-pg-app" -o name
k rollout status "deployment/$RELEASE" --timeout=300s
k get pvc
