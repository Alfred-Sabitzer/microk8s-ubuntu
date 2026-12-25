#!/bin/bash
############################################################################################
#
# Configure Rook ceph client profile (needed for ceph-fs)
#
############################################################################################
set -euo pipefail
trap 'rc=$?; echo "Exiting with status $rc"; exit $rc' EXIT

indir=$(dirname "$0")

WAIT_SECONDS="${WAIT_SECONDS:-180}"
RETRY_ATTEMPTS=5
RETRY_DELAY=10
NAMESPACE="${NAMESPACE:-rook-ceph}"

KUBECTL="sudo microk8s.kubectl"
export external_namespace="rook-ceph-external"

#createCephClientProfile

sudo microk8s kubectl patch clientprofile ${external_namespace} \
  -n ${NAMESPACE} \
  --type merge \
  -p '{"spec":{"cephFs":{"kernelMountOptions":{"ms_mode":"crc"}}}}'
date
until sudo microk8s kubectl get cm ceph-csi-config -n ${NAMESPACE}  \
  -o jsonpath='{.data.config\.json}' |
  jq -e '.[0].cephFS.kernelMountOptions == "ms_mode=crc"' >/dev/null; do
    date
    echo "Waiting for CephFS kernel mount option to be configured..."
    sleep 5
    sudo microk8s kubectl patch clientprofile ${external_namespace} \
      -n ${NAMESPACE} \
      --type merge \
      -p '{"spec":{"cephFs":{"kernelMountOptions":{"ms_mode":"crc"}}}}'
done
date

echo "CephFS kernel mount option configured successfully."

exit