#!/bin/bash
############################################################################################
#
# sudo microk8s Konfiguration kubearmor
#
# Infer repository core for addon kubearmor
#
############################################################################################
set -euo pipefail

echo "Checking if sudo microk8s is installed..."
if ! command -v sudo microk8s &> /dev/null; then
  echo "Error: sudo microk8s is not installed. Please install sudo microk8s first."
  exit 1
fi

echo "Disabling kubearmor if enabled..."
sudo microk8s disable kubearmor || true

sudo microk8s status --wait-ready

echo "Enabling kubearmor addon..."
sudo microk8s enable kubearmor

sudo microk8s status --wait-ready

echo "Kubearmor is now ready to use"