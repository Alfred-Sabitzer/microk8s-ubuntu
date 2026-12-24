#!/bin/bash
############################################################################################
#
# Install and configure Harbor on MicroK8s.
#
# https://github.com/goharbor/harbor
# https://goharbor.io/
# https://goharbor.io/docs/2.15.0/install-config/harbor-ha-helm/
#
############################################################################################
set -euo pipefail
#shopt -o -s xtrace #—Displays each command before it is executed.

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

usage() {
  cat <<EOF
Usage: $(basename "$0") [--help]

Install or refresh Harbor on MicroK8s.

Environment variables:
  K8S_ENVIRONMENT      Environment suffix used in the default hostname (default: test)
  NAMESPACE            Namespace for the Harbor resources (default: harbor)
  HARBOR_HOSTNAME      External Harbor hostname (default: harbor.${K8S_ENVIRONMENT}.slainte.at)
  HARBOR_STORAGE_CLASS Storage class used for Harbor persistent volumes (default: cephfs)
  WAIT_SECONDS         Helm wait timeout in seconds (default: 180)
  RETRY_ATTEMPTS       Number of retries for kubectl apply/delete operations (default: 5)
  RETRY_DELAY          Delay in seconds between retries (default: 5)
  MICROK8S_CMD         Optional override for the MicroK8s CLI prefix (for example: "sudo microk8s")
EOF
}

die() { echo "Error: $*" >&2; exit 1; }

retry() {
  local attempts="$1"
  shift
  local delay="$1"
  shift
  local attempt
  for attempt in $(seq 1 "$attempts"); do
    if "$@"; then
      return 0
    fi
    echo "Attempt ${attempt}/${attempts} failed. Retrying in ${delay}s..."
    sleep "$delay"
  done
  return 1
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || die "Required command not found: $cmd"
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

require_command envsubst
require_command find

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

MICROK8S_CMD_VALUE="sudo microk8s"
read -r -a MICROK8S_CMD_ARRAY <<< "$MICROK8S_CMD_VALUE"

if [[ ${#MICROK8S_CMD_ARRAY[@]} -eq 0 ]]; then
  die "MICROK8S_CMD must not be empty"
fi

require_command "${MICROK8S_CMD_ARRAY[0]}"

KUBECTL_CMD="${MICROK8S_CMD_VALUE} kubectl"
HELM_CMD="${MICROK8S_CMD_VALUE} helm"

export NAMESPACE="${NAMESPACE:-harbor}"
export K8S_ENVIRONMENT="${K8S_ENVIRONMENT:-test}"
# FIX: Explicitly ensure the protocol is appended here
export HARBOR_HOSTNAME="https://harbor.${K8S_ENVIRONMENT}.slainte.at"
export HARBOR_STORAGE_CLASS="${HARBOR_STORAGE_CLASS:-ceph-rbd}"
export HARBOR_HELM_REPO_URL="${HARBOR_HELM_REPO_URL:-https://helm.goharbor.io}"
export HARBOR_HELM_RELEASE_NAME="${HARBOR_HELM_RELEASE_NAME:-harbor}"
WAIT_SECONDS="${WAIT_SECONDS:-180}"
RETRY_ATTEMPTS="${RETRY_ATTEMPTS:-5}"
RETRY_DELAY="${RETRY_DELAY:-5}"

delete_yaml_resources() {
  local file="$1"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst < "$file" | ${KUBECTL_CMD} delete --ignore-not-found=true -f -; then
    die "Failed to delete resources from $file"
  fi
}

apply_yaml_resources() {
  local file="$1"
  if ! retry "$RETRY_ATTEMPTS" "$RETRY_DELAY" envsubst < "$file" | ${KUBECTL_CMD} apply -f -; then
    die "Failed to apply $file after $RETRY_ATTEMPTS attempts"
  fi
}

echo "Using namespace: $NAMESPACE"
echo "Using Harbor hostname: $HARBOR_HOSTNAME"
echo "Using storage class: $HARBOR_STORAGE_CLASS"

echo "Uninstalling any existing Harbor release..."
${HELM_CMD} uninstall "$HARBOR_HELM_RELEASE_NAME" --namespace "$NAMESPACE" --ignore-not-found=true || true

echo ""
echo "Finding YAML files in $SCRIPT_DIR..."
mapfile -t yamls < <(find "$SCRIPT_DIR" -maxdepth 1 -type f \( -iname "*.yaml" -o -iname "*.yml" \) | sort -r)

echo "Found ${#yamls[@]} YAML file(s)."
echo ""
echo "========== delete YAML resources =========="
for f in "${yamls[@]}"; do
  echo ""
  echo "Deleting: $f"
  delete_yaml_resources "$f"
done

mapfile -t yamls < <(find "$SCRIPT_DIR" -maxdepth 1 -type f \( -iname "*.yaml" -o -iname "*.yml" \) | sort)
echo "Found ${#yamls[@]} YAML file(s)."
echo ""
echo "========== apply YAML resources =========="
for f in "${yamls[@]}"; do
  echo ""
  echo "Applying: $f"
  apply_yaml_resources "$f"
done

echo "Adding Harbor Helm repository..."
if ! ${HELM_CMD} repo add harbor "$HARBOR_HELM_REPO_URL" >/dev/null 2>&1; then
  echo "Updating existing Harbor Helm repository..."
  ${HELM_CMD} repo update >/dev/null
fi

# ${HELM_CMD} fetch harbor/harbor --untar
#
# Extract password

dbpassword=$(${KUBECTL_CMD} get secrets -n $NAMESPACE postgres -o json | jq .data.password | sed 's/"//g' | base64 -d)

echo "Installing Harbor Helm chart... ${HELM_CMD} upgrade $HARBOR_HELM_RELEASE_NAME harbor/harbor "
# --debug

${HELM_CMD}  upgrade --install "$HARBOR_HELM_RELEASE_NAME" harbor/harbor \
  --create-namespace \
  --namespace "$NAMESPACE" \
  --wait \
  --set expose.type=clusterIP \
  --set expose.tls.enabled=false \
  --set externalURL="$HARBOR_HOSTNAME" \
  --set cache.enabled="true" \
  --set persistence.enabled="true" \
  --set persistence.resourcePolicy=keep \
  --set persistence.persistentVolumeClaim.registry.existingClaim="" \
  --set persistence.persistentVolumeClaim.registry.storageClass="$HARBOR_STORAGE_CLASS" \
  --set persistence.persistentVolumeClaim.jobservice.jobLog.existingClaim="" \
  --set persistence.persistentVolumeClaim.jobservice.jobLog.storageClass="$HARBOR_STORAGE_CLASS" \
  --set persistence.persistentVolumeClaim.database.existingClaim="" \
  --set persistence.persistentVolumeClaim.database.storageClass="$HARBOR_STORAGE_CLASS" \
  --set persistence.persistentVolumeClaim.database.existingClaim="" \
  --set persistence.persistentVolumeClaim.database.storageClass="$HARBOR_STORAGE_CLASS" \
  --set persistence.persistentVolumeClaim.redis.existingClaim="" \
  --set persistence.persistentVolumeClaim.redis.storageClass="$HARBOR_STORAGE_CLASS" \
  --set persistence.persistentVolumeClaim.trivy.existingClaim="" \
  --set persistence.persistentVolumeClaim.trivy.storageClass="$HARBOR_STORAGE_CLASS" \
  --set database.internal.password="${dbpassword}" \
  --set existingSecretAdminPassword="secretadminpassword" \
  --set existingSecretAdminPasswordKey="password" \
  --set existingSecretSecretKey="secretadminpassword" \
  --set trivy.enabled=true \
  --set trivy.timeout=15m0s \
  --set "trivy.extraEnvVars[0].name=TRIVY_CUSTOM_DOC_NAMESPACE,trivy.extraEnvVars[0].value=${HARBOR_HOSTNAME}" \
  --set metrics.enabled="true" \
  --set metrics.serviceMonitor.enabled="false"


# # Just in case you want to use persistent volumes with a specific storage class, you can uncomment the following lines and provide the appropriate storage class name. Make sure to create the necessary PersistentVolumeClaims before running the script.
  # --set persistence.persistentVolumeClaim.registry.accessMode=ReadWriteMany \
  # --set persistence.persistentVolumeClaim.jobservice.jobLog.accessMode="ReadWriteMany" \
  # --set persistence.persistentVolumeClaim.database.accessMode="ReadWriteMany" \
  # --set persistence.persistentVolumeClaim.redis.accessMode="ReadWriteMany" \
  # --set persistence.persistentVolumeClaim.trivy.accessMode="ReadWriteMany" \
# # Harbor Helm chart supports using existing secrets for registry credentials, but this is not used in this script. If you want to use an existing secret, you can uncomment the following lines and provide the appropriate secret name and key.
  # --set registry.existingSecret="registrysecret" \
  # --set registry.existingSecretKey="password" \
  # --set registry.credentials.existingSecret="registrycredentials"


# now label the services right after the helm install, so that the prometheus operator can pick them up
echo "Labeling Harbor services for Prometheus monitoring..."
${KUBECTL_CMD} label service -n "$NAMESPACE" "$HARBOR_HELM_RELEASE_NAME"-core metrics=enabled --overwrite
${KUBECTL_CMD} label service -n "$NAMESPACE" "$HARBOR_HELM_RELEASE_NAME"-jobservice metrics=enabled --overwrite
${KUBECTL_CMD} label service -n "$NAMESPACE" "$HARBOR_HELM_RELEASE_NAME"-registry metrics=enabled --overwrite
${KUBECTL_CMD} label service -n "$NAMESPACE" "$HARBOR_HELM_RELEASE_NAME"-exporter metrics=enabled --overwrite


# Add additional trusted Docker repositories as needed
# Example for a custom Docker repository
sudo mkdir --parents /var/snap/microk8s/current/args/certs.d/${K8S_HARBOR_REGISTRY}
cat <<EOF | sudo tee /var/snap/microk8s/current/args/certs.d/${K8S_HARBOR_REGISTRY}/hosts.toml
server = "https://${K8S_HARBOR_REGISTRY}"

[host."https://${K8S_HARBOR_REGISTRY}"]
  capabilities = ["pull", "resolve"]
  ca = ["/usr/local/share/ca-certificates/k8s-root-ca-secret.crt"]  
EOF

# Containerd Registry Mirrors
sudo mkdir --parents /var/snap/microk8s/current/args/certs.d/ghcr.io
cat <<EOF | sudo tee /var/snap/microk8s/current/args/certs.d/ghcr.io/hosts.toml
server = "https://ghcr.io"

[host."https://${K8S_HARBOR_REGISTRY}"]
  capabilities = ["pull", "resolve"]
  override_path = true
EOF

sudo mkdir --parents /var/snap/microk8s/current/args/certs.d/hub.docker.com
cat <<EOF | sudo tee /var/snap/microk8s/current/args/certs.d/hub.docker.com/hosts.toml
server = "https://hub.docker.com"

[host."https://${K8S_HARBOR_REGISTRY}"]
  capabilities = ["pull", "resolve"]
  override_path = true
EOF

sudo mkdir --parents /var/snap/microk8s/current/args/certs.d/docker.io
cat <<EOF | sudo tee /var/snap/microk8s/current/args/certs.d/docker.io/hosts.toml
server = "https://docker.io"

# 1. Priorität: Harbor Proxy-Cache (für alle normalen Pods, wenn Harbor läuft)
[host."https://${K8S_HARBOR_REGISTRY}"]
  capabilities = ["pull", "resolve"]
  override_path = true

# 2. Fallback: Lokaler MicroK8s Pull-Through-Cache (greift beim Reboot, solange Harbor noch startet)
[host."http://localhost:32000"]
  capabilities = ["pull", "resolve"]

EOF


echo "Installation done. You can access Harbor at: $HARBOR_HOSTNAME"
exit

Test:

sudo microk8s ctr images pull --hosts-dir /var/snap/microk8s/current/args/certs.d ghcr.io/cloudnative-pg/cloudnative-pg:1.31.0

sudo microk8s ctr images pull harbor.test.slainte.at/ghcr.io/cloudnative-pg/cloudnative-pg:1.31.0

sudo microk8s ctr images pull --hosts-dir /var/snap/microk8s/current/args/certs.d docker.io/goharbor/registry-photon:v2.16.0
sudo microk8s ctr images pull harbor.test.slainte.at/docker.io/goharbor/registry-photon:v2.16.0







Ja, das funktioniert technisch einwandfrei – die eingebaute MicroK8s-Registry basiert auf der offiziellen Docker Distribution (registry:2) und unterstützt einen Pull-Through-Cache (Proxy) für docker.io.
Dabei gibt es allerdings zwei wichtige Besonderheiten zu beachten:
1. Docker-Registry-Limitation: Eine einzelne Instanz von registry:2 kann entweder als Push-Registry oder als Pull-Through-Cache laufen (sobald proxy aktiviert ist, sind docker push-Befehle an diese Registry deaktiviert).
2. Kein Prefix in hosts.toml: containerd kann in der hosts.toml nicht unterscheiden, ob der Pull vom Harbor-Pod oder von einem anderen Pod kommt (es gilt immer node-weit). Damit nur Harbor die lokale Registry nutzt und alle anderen Pods über harbor.test.slainte.at gehen, musst du in der Harbor values.yaml einen Image-Prefix oder ein eigenes Repository-Mapping nutzen, oder die lokale Registry als zweiten Fallback in die hosts.toml eintragen.

Option 1: Die lokale Registry als Pull-Through-Cache konfigurieren & als Fallback nutzen (Am saubersten)

Du konfigurierst die MicroK8s-Registry als Proxy für https://docker.io und trägst sie in der docker.io/hosts.toml als zweiten Eintrag hinter Harbor ein.
• Wenn Harbor läuft: containerd zieht alles über harbor.test.slainte.at.
• Beim Reboot (Harbor noch down): harbor.test.slainte.at schlägt fehl -> containerd fällt automatisch auf http://localhost:32000 zurück -> die lokale Registry zieht/liefert die Harbor-Images -> Harbor fährt hoch.

1. MicroK8s-Registry auf Proxy-Modus umstellen

Bearbeite die ConfigMap der MicroK8s-Registry im Namespace container-registry:
bash
sudo microk8s kubectl edit configmap registry-config -n container-registry
Verwende Code mit Vorsicht.
Ergänze am Ende von config.yml den proxy-Block:
yaml
    proxy:
      remoteurl: https://docker.io
      # Optional, falls du Docker Hub Rate-Limits vermeiden willst:
      # username: dein_dockerhub_user
      # password: dein_dockerhub_token
Verwende Code mit Vorsicht.
Starte danach den Registry-Pod neu, damit die Konfiguration greift:
bash
sudo microk8s kubectl rollout restart deployment/registry -n container-registry
Verwende Code mit Vorsicht.

2. hosts.toml für docker.io anpassen

Trage in /var/snap/microk8s/current/args/certs.d/docker.io/hosts.toml beide Hosts ein (containerd arbeitet sie von oben nach unten ab):
toml
server = "https://docker.io"

# 1. Priorität: Harbor Proxy-Cache (für alle normalen Pods, wenn Harbor läuft)
[host."https://slainte.at"]
  capabilities = ["pull", "resolve"]
  override_path = true

# 2. Fallback: Lokaler MicroK8s Pull-Through-Cache (greift beim Reboot, solange Harbor noch startet)
[host."http://localhost:32000"]
  capabilities = ["pull", "resolve"]
Verwende Code mit Vorsicht.
(Hinweis: Bei localhost:32000 darf kein override_path = true stehen, da registry:2 standardmäßig direkt auf /v2/goharbor/... lauscht).

Option 2: Nur Harbor explizit über die lokale Registry ziehen lassen

Wenn du verhindern willst, dass beim Reboot auch andere Pods über localhost:32000 ziehen (und dort den Cache füllen), musst du in der Harbor values.yaml die Image-Namen nicht auf docker.io zeigen lassen, da containerd docker.io immer über die docker.io/hosts.toml routet.
Da registry:2 als Pull-Through-Cache aber keine eigenen Namespaces umschreiben kann (es erwartet exakt den Upstream-Pfad library/nginx oder goharbor/harbor-core), ist Option 1 deutlich einfacher und wartungsärmer:
• In der Harbor values.yaml bleiben einfach die Standard-Images (goharbor/...) stehen.
• Du musst bei zukünftigen Harbor-Upgrades keine values.yaml mehr anpassen.
• Beim Reboot holt sich Kubernetes die Harbor-Images blitzschnell aus dem lokalen Cache (localhost:32000), und sobald Harbor oben ist, übernimmt wieder harbor.test.slainte.at als primärer Host.

Wichtiger Check zum Schluss

Stelle sicher, dass im Harbor-Projekt (der Proxy-Cache auf harbor.test.slainte.at) als Upstream-URL ebenfalls https://docker.io eingetragen ist. Danach kannst du den Fallback sofort testen, indem du Harbor kurz herunterskalierst oder einen Reboot durchführst.
Soll ich dir den Ansible-Task für das Patchen der registry-config ConfigMap und das Schreiben der kombinierten hosts.toml zusammenstellen?
