#!/usr/bin/env bash
############################################################################################
#
# Test Harbor Export
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition

set -euo pipefail

# Change to the exported backup directory.
cd "${1:?Backup directory}"

# Verify every exported file against the recorded checksums.
sha256sum -c SHA256SUMS

# An empty errors log indicates that the export completed without errors.
[[ ! -s errors.log ]]

# Validate that every JSON file contains valid JSON.
find . -name '*.json' -exec jq empty {} \;

echo OK
