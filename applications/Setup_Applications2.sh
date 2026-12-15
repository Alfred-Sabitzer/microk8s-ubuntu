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

exit

# OpenBao
${indir}/openBao/openBao.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/openBao/openBao.sh" >&2
${indir}/check_running_pods.sh
${indir}/openBao/openBao_setup.sh
echo "👍 ${indir}/openBao/openBao_setup.sh" >&2
${indir}/openBao/openbao_dashboards.sh
echo "👍 ${indir}/openBao/openBao_dashboards.sh" >&2

cat <<EOF
#############################################################################################
#
# OpenBao is installed
# Do the provisioning with values from keepassxc
#
# Go On with Setup_Applications2.sh
#
#############################################################################################
EOF

exit