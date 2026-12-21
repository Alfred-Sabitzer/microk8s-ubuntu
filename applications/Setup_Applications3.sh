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

# WebHook
${indir}/webhook/observability/observability.sh                         # Configure Alert-Manager
${indir}/webhook/observability/BlackBoxExporter.sh                      # Install Blackbox Exporter
${indir}/check_running_pods.sh
${indir}/webhook/helm/helm_deploy.sh install webhook.env                # Install Webhook
${indir}/webhook/observability/community_load.sh                        # load community alerts
${indir}/webhook/observability/dashboard.sh                             # Load Webhook Dashboard for Grafana
echo "👍 Webhook Installed and Configured" >&2


# Test
${indir}/test/test.sh                                                   # Configure Namespace
${indir}/test/helm-busybox/helm_deploy.sh install helm-busybox.env      # Install busybox
${indir}/test/helm-dummy/helm_deploy.sh install dummy.env               # Install dummy
${indir}/check_running_pods.sh
echo "👍 ${indir}/test/test.sh" >&2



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