# 5. CreateSMTPSecret.sh
# Das SMTP-Passwort sollte nicht Bestandteil der AlertmanagerConfig oder des GitHub-Repositorys sein.
# #!/usr/bin/env bash

# set -euo pipefail

# NAMESPACE="observability"
# SECRET_NAME="alertmanager-smtp"

# read -r -s -p "SMTP password: " SMTP_PASSWORD
# echo

# printf '%s' "${SMTP_PASSWORD}" | \
#   microk8s kubectl create secret generic \
#     "${SECRET_NAME}" \
#     --namespace "${NAMESPACE}" \
#     --from-file=password=/dev/stdin \
#     --dry-run=client \
#     -o yaml | \
#   microk8s kubectl apply -f -

# unset SMTP_PASSWORD

# Das Skript ist wiederholt ausführbar und aktualisiert ein bereits vorhandenes Secret.
# Alternativ kannst du das Secret über OpenBao und den External Secrets Operator bereitstellen.
