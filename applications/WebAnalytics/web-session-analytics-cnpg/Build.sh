#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
docker build --pull -t web-session-analytics:1.0.0 .
