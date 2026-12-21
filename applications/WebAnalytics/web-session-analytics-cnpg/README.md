# Web Session Analytics

Runnable starter implementation for Alpine 3.23, PHP 8.4, NGINX, Redis and PostgreSQL. All timestamps are stored as timestamptz; PHP uses Europe/Vienna.

## Local development

Set POSTGRES_PASSWORD and ANALYTICS_PASSWORD in your shell or a private .env file. Run `./Start.sh`, then open http://localhost:8080. Click Load / refresh analytics and authenticate as admin using ANALYTICS_PASSWORD. Run `tests/Test.sh` after readiness succeeds (export ANALYTICS_PASSWORD in the shell). Local cookies are intentionally not Secure; use HTTPS in production.

## Kubernetes

Install the community CloudNativePG operator first. Enable MicroK8s helm3 if needed. Select a supported operator chart version using `microk8s helm3 search repo cnpg/cloudnative-pg --versions` after adding the repository (see InstallCNPG.sh). Set CNPG_CHART_VERSION and run ./InstallCNPG.sh.

Provision Redis separately. Inspect storage classes with `microk8s kubectl get storageclass`. Prefer a Ceph RBD class with independent failure domains; default storage is used if cnpg.storageClass is empty. Create namespace web and a Secret named web-session-analytics containing ANALYTICS_PASSWORD and optionally REDIS_PASSWORD. CNPG generates the database credentials and initializes app/schema.sql on first bootstrap. Existing databases are not migrated automatically. Build and push the application image.

```bash
microk8s helm3 upgrade --install web helm/web-session-analytics -n web --create-namespace --set image=YOUR_REGISTRY/web-session-analytics:1.0.0 --set redisHost=YOUR_REDIS --set cnpg.storageClass=YOUR_RBD_CLASS
```

The application connects to web-pg-rw using web-pg-app credentials and TLS encryption (sslmode=require, without CA identity verification). Configure certificate verification for production. Run tests/TestCNPG.sh. Disable monitoring.enabled if Prometheus Operator CRDs are absent. CNPG PodMonitor selection depends on your Prometheus configuration. Set cnpg.enabled=false to use an external PostgreSQL database and supply its credentials in the existing secret. Docker Compose remains unchanged for local development. Three instances use asynchronous replication by default; zero data loss is not guaranteed. Configure backups to independent object storage and test restores before production. Do not uninstall the release or delete the Cluster without a verified backup. Pin a supported PostgreSQL image digest before production.

Configure trustedProxyCIDRs only for verified ingress proxies. Expose only the application service through HTTPS. Restrict management traffic with network policies. Set geoipConfig to an existing PVC containing licensed MMDB files. Import monitoring/grafana-dashboard.json into Grafana. The additional CNPG dashboard assumes native CNPG metrics are scraped.

## Data and privacy

Raw client IP is shown only in the current response, not persisted by the application. Random session cookies are hashed before database storage. Browser diagnostics are stored per session; enable only with an appropriate legal basis. Configure a scheduled SQL cleanup, e.g. `DELETE FROM sessions WHERE seen < now() - interval '30 days';` (not automated in this starter). Analytics counts sessions last seen in the selected window; request totals are lifetime totals of those sessions, not exact windowed request counts. Pod grouping reflects the last pod per session. Redis expiry defines a 30-minute idle session. Basic authentication is a starter solution; use HTTPS and replace with OIDC for production. Do not expose diagnostics publicly if internal pod details are sensitive.

## Scope and limitations

This starter includes current session diagnostics, grouped bar charts, timeline buckets, local GeoIP lookup, shared sessions, HTTP and FPM metrics, health/readiness endpoints, Helm and a 12-panel operational dashboard. No world map, OIDC, history UI, CSV export, automated retention, session-specific Prometheus metrics, or hardened non-root/read-only configuration yet. UDP log transport may lose metrics under load. GeoIP databases are not distributed. Composer dependencies resolve at build time; generate and commit a lockfile before production. External database/Redis TLS and network policies must be configured for the target environment. Docker and Helm runtime validation was not available in the creation environment.
