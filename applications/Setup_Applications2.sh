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

# kyverno
${indir}/kyverno/kyverno.sh
${indir}/kyverno/kyverno_dashboards.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/kyverno/kyverno.sh" >&2

# webhook
${indir}/webhook/webhook.sh
${indir}/webhook/helm/helm_deploy.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/webhook/webhook.sh" >&2

# velero
${indir}/velero/velero.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/velero/velero.sh" >&2

# duplicati
${indir}/duplicati/duplicati.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/duplicati/duplicati.sh" >&2

# cloudlena
${indir}/cloudlena/cloudlena.sh
${indir}/cloudlena/helm/helm_deploy.sh
${indir}/check_running_pods.sh
echo "👍 ${indir}/cloudlena/cloudlena.sh" >&2


cat <<EOF
#############################################################################################
#
# applications are installed
#
# Webhook for emailing and alarming over NextCloud Talk is installed. Use it in your services.
#
# Velero does automated backups.
#
# Configure Duplicati well (and use Webhook)
#
# cloudlena is available.
#
# Kittens Wear Velvet: Kyverno, Webhook, Velero, Duplicati, Cloudlena 😁
#
# Continue with Setup_Applications3.sh
#
#############################################################################################
EOF

exit