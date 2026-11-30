# Duplicate Backup

https://duplicati.com/


## Architecture

                  MicroK8s Cluster
                ┌───────────────────────┐
                │                       │
Browser ───────►│ Istio Gateway         │
                │       │               │
                │       ▼               │
                │ Duplicati Service     │
                │       │               │
                │       ▼               │
                │ Duplicati Pod         │
                │   │             │     │
                │   ▼             ▼     │
                │ PVC /config   PVC /backups
                │                       │
                └───────┬───────────────┘
                        │
              ┌─────────┴──────────┐
              │                    │
              ▼                    ▼
       S3 BucketClaim          NFS export
       (Source)                (Backup target)

##

The Helm chart creates the config PVC on `ceph-rbd` and provisions the source
bucket using the `BucketClaim`/`BucketAccess` API shown in the Duplicity
example. The NFS backup PV/PVC is opt-in until its server and export path are
known. Enable it by setting `persistence.backups.enabled=true` and providing
`persistence.backups.server` and `persistence.backups.path`.
