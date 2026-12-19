# MicroK8s alerting tests

Requires Bash, GNU date, curl, jq, microk8s kubectl. Establish port forwards in separate terminals for Prometheus (9090), Alertmanager (9093), and service webhook-webhook in namespace webhook (8080). Discover actual service names with microk8s kubectl get svc -n observability. Override PROMETHEUS_URL, ALERTMANAGER_URL, WEBHOOK_URL, NS, PROM_RELEASE, HEALTH_PATH, TIMEOUT as needed.

Run ./RunAllTests.sh for read-only checks. 
Run ALLOW_NOTIFICATIONS=1 ./RunAllTests.sh to enable synthetic notifications (use test recipients). 
Synthetic API alerts expire after ten minutes; the end-to-end rule is deleted on exit. 
Resolved notifications may follow. 
Receiver names and job labels follow the proposed configuration. 
The end-to-end test verifies rule evaluation and receiver selection, not actual delivery. 

Confirm delivery independently in test mailbox/Nextcloud or correlated webhook logs. The direct webhook payload assumes POST / and GET /healthz and /metrics. No live cluster testing was performed; 
Bash syntax was checked.
