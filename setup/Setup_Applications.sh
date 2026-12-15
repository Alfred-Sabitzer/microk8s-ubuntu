#!/bin/bash
############################################################################################
#
# Install Basic Applications on MicroK8S
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it's executed.
shopt -o -s nounset #-No Variables without definition
indir="$(dirname "$0")"

on_error() {
  local rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf  '❌  Error: script failed with exit code %s\n' "$rc" >&2
  fi
}

trap on_error EXIT

${indir}/Istio/Istio.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/Istio/Istio.sh" >&2
${indir}/CephPrometheus/CephPrometheus.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/CephPrometheus/CephPrometheus.sh" >&2
#${indir}/kubearmor/kubearmor.sh
#${indir}/check_running_pods.sh
#echo "👍 ${indir}/kubearmor/kubearmor.sh" >&2

${indir}/check_running_pods.sh
echo "👍 ${indir}/CephPrometheus/CephPrometheus.sh" >&2

cat <<EOF
#############################################################################################
#
# Now the infrastructure Applications are installed. The Basis is running and ready to use
# 
#############################################################################################
#
# ${indir}/ca/scripts/create_client_certificate.sh <email> <password>
#
# Install this certificate on your client (then you will be able to connect to the system)
#
# 
#############################################################################################
#
# You can continue with the installation of openBao and MicroK8S Registry and other applications.
# See the Setup_Applications.sh script in the applications directory.
#
#############################################################################################
EOF
exit
#
