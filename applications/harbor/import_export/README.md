# Harbor migration – Bash baseline for v2.16.0
Requires Bash, curl, jq and GNU coreutils. Set HARBOR_URL (HTTPS), HARBOR_USER and optionally HARBOR_CA_CERT. Password is prompted or read from HARBOR_PASSWORD. Curl authentication arguments may be visible to local privileged processes; run on a trusted host. Backups may contain secrets despite filtering; encrypt and restrict access.

1. ./TestHarborAPI.sh
2. ./ExportHarbor.sh backup-source
3. ./TestExport.sh backup-source
4. ./BackupHelm.sh helm-source
5. Set HARBOR_URL and credentials for target.
6. ./ImportHarbor.sh backup-source --dry-run
7. ./ImportHarbor.sh backup-source --apply
8. ./ExportHarbor.sh backup-target
9. ./CompareHarbor.sh backup-source backup-target

Core import only: local users, normal projects, public/auto_scan metadata and direct user memberships. No deletes. Existing roles and project metadata may be changed. Review before apply. Groups, global admin roles, proxy projects, robots, quotas, labels, retention, immutable rules, scanners, webhooks, replication, schedules and global settings are export-only and require manual restoration. Images are inventory only; use Harbor replication separately, including OCI accessories. Helm backup is not a database/storage backup; review values before restoring manually. API endpoint compatibility has not been tested against a live v2.16.0 instance. Export failures are recorded and block import. Bash syntax checked only. API reference: https://github.com/goharbor/harbor/blob/v2.16.0/api/v2.0/swagger.yaml
