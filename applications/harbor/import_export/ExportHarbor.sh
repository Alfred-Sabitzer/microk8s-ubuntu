#!/usr/bin/env bash
############################################################################################
#
# Eport Harbor Configurations
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition
set -euo pipefail
source "$(dirname "$0")/HarborCommon.sh"
version

out=${1:-backup-$(date +%Y%m%d-%H%M%S)}
mkdir "$out"
mkdir "$out/global" "$out/projects"
touch "$out/errors.log"

# Download a Harbor resource and remove sensitive fields before writing it.
save() {
    local mode=$1
    local path=$2
    local file=$3
    local result

    echo "GET $path" >&2

    if [[ $mode == list ]]; then
        result=$(list "$path") || {
            echo "$path" >> "$out/errors.log"
            return
        }
    else
        result=$(api GET "$path") || {
            echo "$path" >> "$out/errors.log"
            return
        }
    fi

    jq '
        walk(
            if type == "object" then
                with_entries(
                    select(.key | test("password|secret|token|credential|private_key|authorization"; "i") | not)
                )
            else
                .
            end
        )
    ' <<<"$result" > "$file"
}

# Export global resources that require pagination.
global_list_exports=(
    users:/users
    groups:/usergroups
    robots:/robots
    registries:/registries
    replication:/replication/policies
    scanners:/scanners
    quotas:/quotas
    labels:/labels?scope=g
    projects:/projects
)
for pair in "${global_list_exports[@]}"; do
    save list "${pair#*:}" "$out/global/${pair%%:*}.json"
done

# Export global resources that can be fetched with a single API request.
global_get_exports=(
    systeminfo:/systeminfo
    configuration:/configurations
    gc:/system/gc/schedule
    scan:/system/scanAll/schedule
)
for pair in "${global_get_exports[@]}"; do
    save get "${pair#*:}" "$out/global/${pair%%:*}.json"
done

[[ -f $out/global/projects.json ]] || exit 2

# Export project-level resources and repository artifacts.
project_list_exports=(
    members:members
    immutable:immutabletagrules
    webhooks:webhook/policies
    repositories:repositories
)
while IFS= read -r project_json; do
    project_name=$(jq -r .name <<<"$project_json")
    project_id=$(jq -r .project_id <<<"$project_json")
    project_dir="$out/projects/$project_name"
    project_endpoint="/projects/$(enc "$project_name")"

    mkdir -p "$project_dir/repos"
    jq . <<<"$project_json" > "$project_dir/project.json"

    for pair in "${project_list_exports[@]}"; do
        save list "$project_endpoint/${pair#*:}" "$project_dir/${pair%%:*}.json"
    done

    save list "/labels?scope=p&project_id=$project_id" "$project_dir/labels.json"

    retention_id=$(jq -r '.metadata.retention_id // "0"' <<<"$project_json")
    if [[ $retention_id != 0 ]]; then
        save get "/retentions/$retention_id" "$project_dir/retention.json"
    fi

    [[ -f $project_dir/repositories.json ]] || continue

    while IFS= read -r repo_json; do
        full_repo_name=$(jq -r .name <<<"$repo_json")
        repo_name=${full_repo_name#*/}
        repo_dir="$project_dir/repos/$repo_name"

        mkdir -p "$repo_dir"
        jq . <<<"$repo_json" > "$repo_dir/repository.json"

        save list \
            "$project_endpoint/repositories/$(enc "$(enc "$repo_name")")/artifacts?with_tag=true&with_label=true" \
            "$repo_dir/artifacts.json"
    done < <(jq -c '.[]' "$project_dir/repositories.json")
done < <(jq -c '.[]' "$out/global/projects.json")

# Record checksums for every exported file except the checksum file itself.
(cd "$out"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)

[[ ! -s $out/errors.log ]] || {
    echo 'Incomplete export' >&2
    exit 2
}
