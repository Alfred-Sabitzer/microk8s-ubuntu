#!/usr/bin/env bash
set -euo pipefail
cd "${1:?Backup directory}"; sha256sum -c SHA256SUMS; [[ ! -s errors.log ]]; find . -name '*.json' -exec jq empty {} \;; echo OK
