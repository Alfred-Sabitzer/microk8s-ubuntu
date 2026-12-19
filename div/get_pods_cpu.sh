#!/usr/bin/env bash
################################################################################
#
# print cpu-consumption of pods
#
# To identify all Pods with the highest CPU requests:
#
################################################################################

set -Eeuo pipefail
sudo microk8s kubectl get pods -A -o json | jq -r '
.items[] |
select(.spec.nodeName != null) |
[
  .metadata.namespace,
  .metadata.name,
  ([.spec.containers[].resources.requests.cpu // "0"]
    | map(
        if endswith("m") then rtrimstr("m") | tonumber
        else tonumber * 1000 end
      ) | add)
] | @tsv' | sort -k3 -nr