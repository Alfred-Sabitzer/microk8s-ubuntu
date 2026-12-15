#!/bin/bash
############################################################################################
#
# Install sudo microk8s and all its components - PART 2
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it's executed.
shopt -o -s nounset #-No Variables without definition
indir="$(dirname "$0")"

# ${indir}/dar_secrets/dar_secrets_encrypt.sh this is done manually for now
${indir}/cis/cis.sh                         # CIS Hardening
echo "👍 ${indir}/cis/cis.sh" >&2
${indir}/MicroK8SMetalLB/MicroK8SMetalLB.sh # Needed for LoadBalancer services
${indir}/check_running_pods.sh
echo "👍 ${indir}/MicroK8SMetalLB/MicroK8SMetalLB.sh" >&2
#${indir}/MicroK8SIngress/MicroK8SIngress.sh # Using istio
#${indir}/check_running_pods.sh
${indir}/MicroK8SCertManager/MicroK8SCertManager.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/MicroK8SCertManager/MicroK8SCertManager.sh" >&2
${indir}/ca/ca.sh
echo "👍 ${indir}/ca/ca.sh" >&2
${indir}/MicroK8SKube/MicroK8SKube.sh # Create the kubeconfig file for sudo microk8s - Play it again
${indir}/check_running_pods.sh
echo "👍 ${indir}/MicroK8SKube/MicroK8SKube.sh" >&2
# ${indir}/MicroK8SDashboard/MicroK8SDashboard.sh -> Use headlamp instead
${indir}/RookCeph/RookCeph.sh  # Ceph external cluster setup
${indir}/check_running_pods.sh
echo "👍 ${indir}/RookCeph/RookCeph.sh" >&2
${indir}/RookCeph/rook_toolbox/rook_toolbox.sh # Rook Ceph Toolbox
${indir}/check_running_pods.sh
echo "👍 ${indir}/RookCeph/rook_toolbox/rook_toolbox.sh" >&2
${indir}/RookCeph/rgw/RookCeph_rgw.sh # Rook Ceph RGW
${indir}/check_running_pods.sh
echo "👍 ${indir}/RookCeph/rgw/RookCeph_rgw.sh" >&2
${indir}/RookCeph/csi-s3/RookCeph_csi_s3.sh # Rook Ceph CSI S3
echo "👍 ${indir}/RookCeph/csi-s3/RookCeph_csi_s3.sh" >&2
${indir}/check_running_pods.sh
${indir}/RookCeph/cosi/RookCeph_cosi.sh # Rook Ceph COSI
echo "👍 ${indir}/RookCeph/cosi/RookCeph_cosi.sh" >&2
${indir}/check_running_pods.sh
${indir}/csi_snapshot/csi_snapshot.sh # Rook Ceph CSI Snapshot
${indir}/check_running_pods.sh
echo "👍 ${indir}/csi_snapshot/csi_snapshot.sh" >&2

cat <<EOF
#############################################################################################
#
# Please adopt Deployments for Observability and other applications to use the Rook/Ceph storageclasses
#
# Feel free to continue with Setup_Applications.sh
#
#############################################################################################
EOF
exit
#