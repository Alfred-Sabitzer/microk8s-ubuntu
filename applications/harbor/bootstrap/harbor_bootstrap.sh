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

######
export HARBOR_PASSWORD=$(sudo microk8s kubectl get secrets -n harbor secretadminpassword -o jsonpath='{.data.password}' | base64 -d)
export HARBOR_USER=$(sudo microk8s kubectl get secrets -n harbor secretadminpassword -o jsonpath='{.data.username}' | base64 -d)


curl -vk \
 --cert /etc/containers/certs.d/harbor.test.slainte.at/client.cert \
 --key /etc/containers/certs.d/harbor.test.slainte.at/client.key \
 --cacert /etc/containers/certs.d/harbor.test.slainte.at/ca.crt  \
 -u ${HARBOR_USER}:${HARBOR_PASSWORD} \
 -H 'Accept: application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json' \
 https://harbor.test.slainte.at/v2/docker.io/goharbor/harbor-portal/manifests/v2.16.0


curl -vk \
 --cert /etc/containers/certs.d/harbor.test.slainte.at/client.cert \
 --key /etc/containers/certs.d/harbor.test.slainte.at/client.key \
 --cacert /etc/containers/certs.d/harbor.test.slainte.at/ca.crt  \
 -u ${HARBOR_USER}:${HARBOR_PASSWORD} \
 -H 'Accept: application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json' \
 https://harbor.test.slainte.at/v2/hub.docker.com/goharbor/harbor-portal/manifests/v2.16.0


sudo microk8s ctr image pull harbor.test.slainte.at/docker.io/goharbor/harbor-portal:v2.16.0
sudo microk8s ctr image pull harbor.test.slainte.at/docker.io/calico/kube-controllers:v3.29.3
sudo microk8s ctr image pull harbor.test.slainte.at/ghcr.io/cloudnative-pg/cloudnative-pg:1.31.0
sudo microk8s ctr image pull harbor.test.slainte.at/registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.18.0
sudo microk8s ctr image pull harbor.test.slainte.at/quay.io/ceph/ceph:v20
sudo microk8s ctr image pull harbor.test.slainte.at/reg.kyverno.io/kyverno/background-controller:v1.20.0

### sudo microk8s ctr image pull harbor.test.slainte.at/gcr.io/k8s-staging-sig-storage/objectstorage-controller:v20250905-controllerv0.2.0-rc1-100-gd904c62
### sudo microk8s ctr image pull coredns/coredns:1.14.3
#### sudo microk8s ctr image pull harbor.test.slainte.at/docker.io/dkbot/hostpath-provisioner:1.6.0


sudo microk8s ctr node:lts-alpine
sudo microk8s ctr otwld/velero-ui:0.12.0




20s         Warning   Failed                   pod/harbor-jobservice-696d5bd6f9-lrcwp   Error: ErrImagePull
6s          Normal    BackOff                  pod/harbor-jobservice-696d5bd6f9-lrcwp   Back-off pulling image "docker.io/goharbor/harbor-jobservice:v2.16.0"
6s          Warning   Failed                   pod/harbor-jobservice-696d5bd6f9-lrcwp   Error: ImagePullBackOff
4m17s       Normal    SandboxChanged           pod/harbor-nginx-5f8bfd557f-fcqln        Pod sandbox changed, it will be killed and re-created.
8s          Normal    Pulling                  pod/harbor-nginx-5f8bfd557f-fcqln        Pulling image "docker.io/goharbor/nginx-photon:v2.16.0"
5s          Warning   Failed                   pod/harbor-nginx-5f8bfd557f-fcqln        Failed to pull image "docker.io/goharbor/nginx-photon:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
5s          Warning   Failed                   pod/harbor-nginx-5f8bfd557f-fcqln        Error: ErrImagePull
21s         Normal    BackOff                  pod/harbor-nginx-5f8bfd557f-fcqln        Back-off pulling image "docker.io/goharbor/nginx-photon:v2.16.0"
21s         Warning   Failed                   pod/harbor-nginx-5f8bfd557f-fcqln        Error: ImagePullBackOff
4m16s       Normal    SandboxChanged           pod/harbor-portal-c7b5cc86-hzp7q         Pod sandbox changed, it will be killed and re-created.
9s          Normal    Pulling                  pod/harbor-portal-c7b5cc86-hzp7q         Pulling image "docker.io/goharbor/harbor-portal:v2.16.0"
5s          Warning   Failed                   pod/harbor-portal-c7b5cc86-hzp7q         Failed to pull image "docker.io/goharbor/harbor-portal:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
5s          Warning   Failed                   pod/harbor-portal-c7b5cc86-hzp7q         Error: ErrImagePull
21s         Normal    BackOff                  pod/harbor-portal-c7b5cc86-hzp7q         Back-off pulling image "docker.io/goharbor/harbor-portal:v2.16.0"
21s         Warning   Failed                   pod/harbor-portal-c7b5cc86-hzp7q         Error: ImagePullBackOff
3m10s       Warning   FailedMount              pod/harbor-redis-0                       MountVolume.MountDevice failed for volume "pvc-e06b9c72-9c13-4a23-9623-242e44b8a226" : kubernetes.io/csi: attacher.MountDevice failed to create newCsiDriverClient: driver name rook-ceph.rbd.csi.ceph.com not found in the list of registered CSI drivers
2m1s        Normal    SandboxChanged           pod/harbor-redis-0                       Pod sandbox changed, it will be killed and re-created.
13s         Normal    Pulling                  pod/harbor-redis-0                       Pulling image "docker.io/goharbor/valkey-photon:v2.16.0"
10s         Warning   Failed                   pod/harbor-redis-0                       Failed to pull image "docker.io/goharbor/valkey-photon:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
10s         Warning   Failed                   pod/harbor-redis-0                       Error: ErrImagePull
27s         Normal    BackOff                  pod/harbor-redis-0                       Back-off pulling image "docker.io/goharbor/valkey-photon:v2.16.0"
27s         Warning   Failed                   pod/harbor-redis-0                       Error: ImagePullBackOff
3m10s       Warning   FailedMount              pod/harbor-registry-586b5bc9dd-vxmcd     MountVolume.MountDevice failed for volume "pvc-4d144691-d473-4f67-a837-6e45ba58d2ce" : kubernetes.io/csi: attacher.MountDevice failed to create newCsiDriverClient: driver name rook-ceph.rbd.csi.ceph.com not found in the list of registered CSI drivers
2m          Normal    SandboxChanged           pod/harbor-registry-586b5bc9dd-vxmcd     Pod sandbox changed, it will be killed and re-created.
4s          Normal    Pulling                  pod/harbor-registry-586b5bc9dd-vxmcd     Pulling image "docker.io/goharbor/registry-photon:v2.16.0"
55s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Failed to pull image "docker.io/goharbor/registry-photon:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
55s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Error: ErrImagePull
55s         Normal    Pulling                  pod/harbor-registry-586b5bc9dd-vxmcd     Pulling image "docker.io/goharbor/harbor-registryctl:v2.16.0"
52s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Failed to pull image "docker.io/goharbor/harbor-registryctl:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
52s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Error: ErrImagePull
15s         Normal    BackOff                  pod/harbor-registry-586b5bc9dd-vxmcd     Back-off pulling image "docker.io/goharbor/registry-photon:v2.16.0"
40s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Error: ImagePullBackOff
15s         Normal    BackOff                  pod/harbor-registry-586b5bc9dd-vxmcd     Back-off pulling image "docker.io/goharbor/harbor-registryctl:v2.16.0"
73s         Warning   Failed                   pod/harbor-registry-586b5bc9dd-vxmcd     Error: ImagePullBackOff
3m10s       Warning   FailedMount              pod/harbor-trivy-0                       MountVolume.MountDevice failed for volume "pvc-e647c75a-9067-48fa-bbc5-9e794592647d" : kubernetes.io/csi: attacher.MountDevice failed to create newCsiDriverClient: driver name rook-ceph.rbd.csi.ceph.com not found in the list of registered CSI drivers
2m1s        Normal    SandboxChanged           pod/harbor-trivy-0                       Pod sandbox changed, it will be killed and re-created.
19s         Normal    Pulling                  pod/harbor-trivy-0                       Pulling image "docker.io/goharbor/trivy-adapter-photon:v2.16.0"
15s         Warning   Failed                   pod/harbor-trivy-0                       Failed to pull image "docker.io/goharbor/trivy-adapter-photon:v2.16.0": rpc error: code = NotFound desc = get image config descriptor: unexpected media type text/html for sha256:0048d62163c63dc5af8d0f43b0845981724ac271303357d5afe895885ae4153a: not found
15s         Warning   Failed                   pod/harbor-trivy-0                       Error: ErrImagePull
30s         Normal    BackOff                  pod/harbor-trivy-0                       Back-off pulling image "docker.io/goharbor/trivy-adapter-photon:v2.16.0"
30s         Warning   Failed                   pod/harbor-trivy-0                       Error: ImagePullBackOff
ansible@k8stest:~$ 
