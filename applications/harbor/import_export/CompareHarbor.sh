#!/usr/bin/env bash
############################################################################################
#
# Compare Helm Versions
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail

# Emit a stable, comparable representation of one Harbor export.
normalize() {
    local export_dir=$1

    # Compare project details, members, and repositories.
    for project_dir in "$export_dir"/projects/*; do
        [[ -d $project_dir ]] || continue

        jq -c '{name, metadata: (.metadata | {public, auto_scan})}' \
            "$project_dir/project.json"

        jq -c --arg project "$(basename "$project_dir")" \
            '.[] | {project: $project, entity_name, entity_type, role_id}' \
            "$project_dir/members.json"

        jq -c '.[] | {repository: .name}' \
            "$project_dir/repositories.json"
    done

    # Compare global users separately from project-specific data.
    jq -c '.[] | {username, email, realname}' \
        "$export_dir/global/users.json"
}

# Store normalized output in temporary files for a deterministic diff.
a=$(mktemp)
b=$(mktemp)
trap 'rm -f "$a" "$b"' EXIT

normalize "$1" | sort > "$a"
normalize "$2" | sort > "$b"
diff -u "$a" "$b"
