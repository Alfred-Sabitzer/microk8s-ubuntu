#!/bin/bash
############################################################################################
#
# Install Postgres and Applications on MicroK8S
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

# MicroK8S_cloud_native_pg
${indir}/MicroK8S_cloud_native_pg/MicroK8S_cloud_native_pg.sh           # cloudnative-pg       # (community) PostgreSQL operator CloudNativePG
${indir}/check_running_pods.sh
echo "👍 ${indir}/MicroK8S_cloud_native_pg/MicroK8S_cloud_native_pg.sh" >&2


cat <<EOF
#############################################################################################
#
# applications are installed
#
# Now we have a Webhook and BlackBoxExporter and alertmanager/prometheus configs 😁
#
# Continue with Setup_Postgres.sh
#
#############################################################################################
EOF

exit