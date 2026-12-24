#!/usr/bin/env bash
############################################################################################
#
# Backup Helm-values
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail
umask 077
out=${1:-helm-backup}; mkdir "$out"; ns=${HARBOR_NAMESPACE:-harbor}; release=${HARBOR_RELEASE:-harbor}
sudo microk8s helm3 get values "$release" -n "$ns" -o yaml > "$out/values.yaml"
sudo microk8s helm3 get manifest "$release" -n "$ns" > "$out/manifest.yaml"
sudo microk8s helm3 list -n "$ns" -o json > "$out/releases.json"
sudo microk8s kubectl get pvc -n "$ns" -o yaml > "$out/pvc.yaml"
