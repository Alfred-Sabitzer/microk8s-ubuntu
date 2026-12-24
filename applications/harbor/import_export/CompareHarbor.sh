#!/usr/bin/env bash
set -euo pipefail
normalize(){ local b=$1; for d in "$b"/projects/*; do [[ -d $d ]] || continue; jq -c '{name,metadata:(.metadata|{public,auto_scan})}' "$d/project.json"; jq -c --arg p "$(basename "$d")" '.[]|{project:$p,entity_name,entity_type,role_id}' "$d/members.json"; jq -c '.[]|{repository:.name}' "$d/repositories.json"; done; jq -c '.[]|{username,email,realname}' "$b/global/users.json"; }
a=$(mktemp); b=$(mktemp); trap 'rm -f "$a" "$b"' EXIT
normalize "$1" | sort > "$a"; normalize "$2" | sort > "$b"; diff -u "$a" "$b"
