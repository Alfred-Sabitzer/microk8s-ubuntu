#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/HarborCommon.sh"
version
out=${1:-backup-$(date +%Y%m%d-%H%M%S)}
mkdir "$out"; mkdir "$out/global" "$out/projects"; touch "$out/errors.log"
save(){ local mode=$1 path=$2 file=$3 r; echo "GET $path" >&2; if [[ $mode == list ]]; then r=$(list "$path") || { echo "$path" >> "$out/errors.log"; return; }; else r=$(api GET "$path") || { echo "$path" >> "$out/errors.log"; return; }; fi; jq 'walk(if type=="object" then with_entries(select(.key|test("password|secret|token|credential|private_key|authorization";"i")|not)) else . end)' <<<"$r" > "$file"; }
for pair in users:/users groups:/usergroups robots:/robots registries:/registries replication:/replication/policies scanners:/scanners quotas:/quotas labels:/labels?scope=g projects:/projects; do save list "${pair#*:}" "$out/global/${pair%%:*}.json"; done
for pair in systeminfo:/systeminfo configuration:/configurations gc:/system/gc/schedule scan:/system/scanAll/schedule; do save get "${pair#*:}" "$out/global/${pair%%:*}.json"; done
[[ -f $out/global/projects.json ]] || exit 2
while IFS= read -r p; do
 name=$(jq -r .name <<<"$p"); id=$(jq -r .project_id <<<"$p"); d="$out/projects/$name"; mkdir -p "$d/repos"; ep="/projects/$(enc "$name")"; jq . <<<"$p" > "$d/project.json"
 for pair in members:members immutable:immutabletagrules webhooks:webhook/policies repositories:repositories; do save list "$ep/${pair#*:}" "$d/${pair%%:*}.json"; done
 save list "/labels?scope=p&project_id=$id" "$d/labels.json"
 rid=$(jq -r '.metadata.retention_id // "0"' <<<"$p"); if [[ $rid != 0 ]]; then save get "/retentions/$rid" "$d/retention.json"; fi
 [[ -f $d/repositories.json ]] || continue
 while IFS= read -r repo; do full=$(jq -r .name <<<"$repo"); name2=${full#*/}; rd="$d/repos/$name2"; mkdir -p "$rd"; jq . <<<"$repo" > "$rd/repository.json"; save list "$ep/repositories/$(enc "$(enc "$name2")")/artifacts?with_tag=true&with_label=true" "$rd/artifacts.json"; done < <(jq -c '.[]' "$d/repositories.json")
done < <(jq -c '.[]' "$out/global/projects.json")
(cd "$out"; find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
[[ ! -s $out/errors.log ]] || { echo 'Incomplete export' >&2; exit 2; }
