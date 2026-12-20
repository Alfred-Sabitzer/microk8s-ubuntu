#!/bin/bash
############################################################################################
#
# Check whether all workloads have rolled out and all active pods are ready
#
############################################################################################
set -euo pipefail

KUBECTL="sudo microk8s kubectl"
TIMEOUT="${TIMEOUT:-600s}"
NAMESPACE="${1:-}" # Optional: pass a namespace as the first argument, otherwise all namespaces

if [[ -n "$NAMESPACE" ]]; then
    NS_FLAG=(-n "$NAMESPACE")
else
    NS_FLAG=(-A)
fi

# 1. Wait until Deployments and StatefulSets/DaemonSets using RollingUpdate have rolled out
# (Skip workloads with the "OnDelete" strategy because rollout status does not support them)
for kind in deployment statefulset daemonset; do
    while IFS=$'\t' read -r ns name strategy; do
        [[ -z "$name" ]] && continue
        [[ "$strategy" == "OnDelete" ]] && continue

        if ! ${KUBECTL} rollout status "$kind/$name" -n "$ns" --timeout="$TIMEOUT" >/dev/null 2>&1; then
            echo "❌  ERROR: Rollout of $kind/$name in namespace '$ns' failed." >&2
            exit 1
        fi
    done < <(${KUBECTL} get "$kind" "${NS_FLAG[@]}" \
        -o jsonpath='{range .items[*]}{.metadata.namespace}{"\t"}{.metadata.name}{"\t"}{.spec.updateStrategy.type}{"\n"}{end}' 2>/dev/null)
done

# 2. Warten, bis alle aktiven Pods (inkl. OnDelete-Pods, ohne abgeschlossene Jobs) Ready sind
if ${KUBECTL} get pods "${NS_FLAG[@]}" --field-selector=status.phase!=Succeeded,status.phase!=Failed --no-headers 2>/dev/null | grep -q .; then
    if ! ${KUBECTL} wait --for=condition=Ready pod \
        "${NS_FLAG[@]}" \
        --field-selector=status.phase!=Succeeded,status.phase!=Failed \
        --timeout="$TIMEOUT" >/dev/null 2>&1; then
        echo "❌  ERROR: Timeout ($TIMEOUT) – the following pods are not ready yet:" >&2
        ${KUBECTL} get pods "${NS_FLAG[@]}" --field-selector=status.phase!=Succeeded,status.phase!=Failed \
            --no-headers | grep -vE '\s([0-9]+)/\1\s+Running' >&2 || true
        exit 1
    fi
fi
##
