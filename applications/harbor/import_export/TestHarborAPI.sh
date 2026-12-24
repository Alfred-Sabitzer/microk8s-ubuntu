#!/usr/bin/env bash
############################################################################################
#
# Test Harbor API
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition

# Stop the script when a command fails or an unset variable is used.
set -euo pipefail

# Load the shared Harbor API functions and configuration.
source "$(dirname "$0")/HarborCommon.sh"

# Confirm that the Harbor API is reachable and report its version.
version

# Verify that the configurations endpoint returns a JSON object.
api GET /configurations | jq -e 'type=="object"' >/dev/null

# Verify that the projects endpoint returns a JSON array.
list /projects | jq -e 'type=="array"' >/dev/null

# All checks passed.
echo OK
