#!/bin/bash

NAMESPACE="kube-public"
CM_NAME="local-registry-hosting"
KEY="localRegistryHosting.v1"

# Aktuellen Inhalt des Keys auslesen
CURRENT_DATA=$(kubectl get configmap "$CM_NAME" -n "$NAMESPACE" -o jsonpath="{.data['${KEY//./\\.}']}")

# Prüfen, ob 'proxy:' bereits vorhanden ist
if echo "$CURRENT_DATA" | grep -q "proxy:"; then
    echo "Der Proxy-Block ist in $CM_NAME bereits vorhanden. Keine Änderung nötig."
else
    # Neuen Block anhängen (Einrückung beachten, da er innerhalb von localRegistryHosting.v1 liegt)
    UPDATED_DATA="${CURRENT_DATA}
proxy:
  remoteurl: https://docker.io
  # Optional, falls du Docker Hub Rate-Limits vermeiden willst:
  # username: dein_dockerhub_user
  # password: dein_dockerhub_token"

    # Über Python/jq oder kubectl patch sauber als JSON-String patchen
    PATCH_JSON=$(python3 -c 'import json, sys; print(json.dumps({"data": {sys.argv[1]: sys.argv[2]}}))' "$KEY" "$UPDATED_DATA")
    
    kubectl patch configmap "$CM_NAME" -n "$NAMESPACE" --type merge -p "$PATCH_JSON"
    echo "Proxy-Block erfolgreich zu $CM_NAME hinzugefügt."
fi
