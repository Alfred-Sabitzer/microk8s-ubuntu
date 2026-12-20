#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"
failed=0
for test in TestPrometheus TestAlertmanager TestWebhook TestServiceMonitor TestBlackboxProbe TestSeverity TestFallback TestEndToEnd; do
  case "$test" in TestSeverity|TestFallback|TestEndToEnd) if [[ ${ALLOW_NOTIFICATIONS:-1} != 1 ]]; then echo "SKIP: $test (notifications disabled)"; continue; fi;; esac
  if bash "$test.sh"; then echo "PASS: $test"; else echo "FAIL: $test"; failed=1; fi
done
exit "$failed"
