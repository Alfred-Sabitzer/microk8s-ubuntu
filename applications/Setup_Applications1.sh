#!/bin/bash
############################################################################################
#
# Install Applications on MicroK8S
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition
indir="$(dirname "$0")"

on_error() {
  local rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf  '❌  Error: script failed with exit code %s\n' "$rc" >&2
  fi
}

trap on_error EXIT

# eso
${indir}/eso/eso.sh
echo "👍 ${indir}/eso/eso.sh" >&2

# eso_definitions
${indir}/eso_definitions/eso_definitions.sh
echo "👍 ${indir}/eso_definitions/eso_definitions.sh" >&2

# Headlamp
${indir}/headlamp/headlamp.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/headlamp/headlamp.sh" >&2

#harbor
${indir}/harbor/harbor.sh
${indir}/check_running_pods.sh
# ${indir}/harbor/cosign.sh
${indir}/harbor/harbor_core_dns.sh
${indir}/harbor/harbor_dashboards.sh
echo "👍 ${indir}/harbor/harbor.sh" >&2

${indir}/check_running_pods.sh

cat <<EOF
#############################################################################################
#
# Applications are installed
#
# for headlamp
# To get a long-lived bearer token for this service account, use:
#
# kubectl create token -n kube-system headlamp-admin --duration=8760h
#
# for harbor there is a basic setup in ./harbor/scripts/post_config.sh
# This script has to run outside of the cluster (with well configured certificates)
#
# Install all your projects in harbor
# Note passwords in keepassxc
# distribute keepassxc into openbao
#
# Go On with Setup_Applications2.sh
#
#############################################################################################
EOF

exit
