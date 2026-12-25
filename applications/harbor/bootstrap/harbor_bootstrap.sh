#!/bin/bash
############################################################################################
#
# Install and configure Harbor on MicroK8s.
#
# Solve the bootstrapping problem
#
############################################################################################
#!/bin/bash
############################################################################################
#
# sudo microk8s enable Registry     # https://microk8s.io/docs/addon-registry
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script  if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
shopt -o -s nounset #-No Variables without definition

trap 'rc=$?; if [ $rc -ne 0 ]; then echo "Script failed with exit $rc" >&2; fi; exit $rc' EXIT

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

KUBECTL="sudo microk8s kubectl"
WAIT_SECONDS="${WAIT_SECONDS:-180}"
RETRY_ATTEMPTS=5
RETRY_DELAY=5

# Stop MicroK8S
max_retries=10
count=0

until sudo microk8s stop; do
  count=$((count+1))
  if [ $count -ge $max_retries ]; then
    echo "Failed to stop sudo microk8s after $max_retries attempts."
    exit 1
  fi
  echo "Retrying microk8s stop in 30s... (Attempt $count/$max_retries)"
  sleep 30
done

echo "microk8s is stopped."

echo "execute sudo ${SCRIPT_DIR}/harbor_toml.sh"
sudo ${SCRIPT_DIR}/harbor_toml.sh

until sudo microk8s start; do
  count=$((count+1))
  if [ $count -ge $max_retries ]; then
    echo "Failed to start sudo microk8s after $max_retries attempts."
    exit 1
  fi
  echo "Retrying sudo microk8s start in 30s... (Attempt $count/$max_retries)"
  sleep 30
done

count=0
until sudo microk8s status --wait-ready; do
  count=$((count+1))
  if [ $count -ge $max_retries ]; then
    echo "microk8s did not become ready after $max_retries attempts."
    exit 1
  fi
  echo "Waiting for microk8s to be ready... (Attempt $count/$max_retries)"
  sleep 30
done

exit

# TEST
# microk8s ctr image pull docker.io/istio/proxyv2:1.32.1-distroless
# microk8s ctr image pull docker.io/istio/proxyv2:1.32.1-distroless
#
# 1. CoreDNS-Image direkt in k8s.io laden
sudo microk8s ctr --namespace k8s.io image pull registry-1.docker.io/coredns/coredns:1.14.3
sudo microk8s ctr --namespace k8s.io image tag registry-1.docker.io/coredns/coredns:1.14.3 docker.io/coredns/coredns:1.14.3

# 2. Registry-Image direkt in k8s.io laden
sudo microk8s ctr --namespace k8s.io image pull registry-1.docker.io/library/registry:2.8.3
sudo microk8s ctr --namespace k8s.io image tag registry-1.docker.io/library/registry:2.8.3 docker.io/library/registry:2.8.3

# 3. Das Istio-Proxy-Image (das du vorhin schon in 'default' geladen hast) nach 'k8s.io' laden
sudo microk8s ctr --namespace k8s.io image pull registry-1.docker.io/istio/proxyv2:1.32.1-distroless
sudo microk8s ctr --namespace k8s.io image tag registry-1.docker.io/istio/proxyv2:1.32.1-distroless docker.io/istio/proxyv2:1.32.1-distroless

sudo microk8s kubectl delete pod -n kube-system -l k8s-app=kube-dns
sudo microk8s kubectl delete pod -n rook-ceph --all