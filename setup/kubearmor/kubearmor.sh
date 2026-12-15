#!/bin/bash
############################################################################################
#
# Enable the KubeArmor community addon on MicroK8s.
#
############################################################################################
set -euo pipefail

die() {
  echo "Error: $*" >&2
  exit 1
}

echo "Checking prerequisites..."
command -v sudo >/dev/null 2>&1 || die "sudo is not installed."
command -v microk8s >/dev/null 2>&1 || die "MicroK8s is not installed or microk8s is not in PATH."

MICROK8S=(sudo microk8s)

"${MICROK8S[@]}" status --wait-ready

addon_enabled() {
  local addon="$1"
  "${MICROK8S[@]}" status | awk -v addon="$addon" '
    /^[[:space:]]*enabled:[[:space:]]*$/ { section = "enabled"; next }
    /^[[:space:]]*disabled:[[:space:]]*$/ { section = "disabled"; next }
    section == "enabled" && $1 == addon { found = 1 }
    END { exit found ? 0 : 1 }
  '
}

echo "Checking the community addon repository..."
if addon_enabled community; then
  echo "community is already enabled."
else
  echo "Enabling the community addon repository..."
  "${MICROK8S[@]}" enable community
  "${MICROK8S[@]}" status --wait-ready
fi

echo "Checking the kubearmor addon..."
if addon_enabled kubearmor; then
  echo "kubearmor is already enabled."
else
  echo "Enabling kubearmor addon..."
  "${MICROK8S[@]}" enable kubearmor
fi

"${MICROK8S[@]}" status --wait-ready

echo "KubeArmor is enabled."