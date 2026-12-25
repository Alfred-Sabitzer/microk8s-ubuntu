
#!/bin/bash

# 1. ConfigMap anlegen (idempotent)
sudo microk8s kubectl create configmap registry-config -n container-registry \
  --from-literal=config.yml="version: 0.1
log:
  fields:
    service: registry
storage:
  cache:
    blobdescriptor: inmemory
  filesystem:
    rootdirectory: /var/lib/registry
http:
  addr: :5000
  headers:
    X-Content-Type-Options: [nosniff]
health:
  storagedriver:
    enabled: true
    interval: 10s
    threshold: 3
proxy:
  remoteurl: https://docker.io
" --dry-run=client -o yaml | sudo microk8s kubectl apply -f -

# 2. ConfigMap in das Deployment mounten
sudo microk8s kubectl patch deployment registry -n container-registry --type='json' -p='[
  {"op": "add", "path": "/spec/template/spec/volumes/-", "value": {"name": "config", "configMap": {"name": "registry-config"}}},
  {"op": "add", "path": "/spec/template/spec/containers/0/volumeMounts/-", "value": {"name": "config", "mountPath": "/etc/docker/registry/config.yml", "subPath": "config.yml"}}
]'

exit