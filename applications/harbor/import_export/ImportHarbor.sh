#!/usr/bin/env bash
############################################################################################
#
# Import Harbor Configurations
#
############################################################################################
#shopt -o -s errexit    #—Terminates  the shell script if a command returns an error code.
#shopt -o -s xtrace #—Displays each command before it is executed.
#shopt -o -s nounset #-No Variables without definition

set -euo pipefail
source "$(dirname "$0")/HarborCommon.sh"

# Validate arguments and the backup before making any API calls.
b=${1:?Backup directory}
mode=${2:---dry-run}
[[ $mode == --apply || $mode == --dry-run ]]
(cd "$b"; sha256sum -c SHA256SUMS)
[[ ! -s $b/errors.log ]]
version

# Print every operation. In apply mode, send the JSON payload to the Harbor API.
change() {
    echo "$mode $1 $2" >&2
    if [[ $mode == --apply ]]; then
        api "$1" "$2" --data-binary @- <<<"$3"
    fi
}

# Restore users, except the built-in administrator. Passwords are never stored
# in the backup, so prompt for a new password for each created user.
users=$(list /users)
while IFS= read -r u; do
    n=$(jq -r .username <<<"$u")
    [[ $n != admin ]] || continue

    if jq -e --arg n "$n" 'any(.[];.username==$n)' <<<"$users" >/dev/null; then
        continue
    fi

    if [[ $mode == --apply ]]; then
        read -rsp "New password for $n: " pw </dev/tty
        echo >&2
        payload=$(jq --arg pw "$pw" '{username,email,realname,comment:(.comment//""),password:$pw}' <<<"$u")
        change POST /users "$payload"
        unset pw payload
    else
        echo "Would create user $n"
    fi
done < <(jq -c '.[]' "$b/global/users.json")

# Restore projects and their user memberships. Proxy projects are not supported.
projects=$(list /projects)
for d in "$b"/projects/*; do
    [[ -d $d ]] || continue

    p=$(cat "$d/project.json")
    n=$(jq -r .name <<<"$p")
    ep="/projects/$(enc "$n")"

    if [[ $(jq -r '.registry_id//0' <<<"$p") != 0 ]]; then
        echo "SKIP proxy $n" >&2
        continue
    fi

    metadata=$(jq '.metadata|{public,auto_scan}|with_entries(select(.value!=null))' <<<"$p")
    exists=false

    if jq -e --arg n "$n" 'any(.[];.name==$n)' <<<"$projects" >/dev/null; then
        exists=true
        change PUT "$ep" "$(jq -n --argjson m "$metadata" '{metadata:$m}')"
    else
        change POST /projects "$(jq -n --arg n "$n" --argjson m "$metadata" '{project_name:$n,metadata:$m}')"
    fi

    # Existing projects are queried for current memberships. A new project has
    # no members yet, and dry-run mode avoids API calls that would create it.
    members='[]'
    if [[ $exists == true || $mode == --apply ]]; then
        members=$(list "$ep/members")
    fi

    while IFS= read -r m; do
        name=$(jq -r .entity_name <<<"$m")
        role=$(jq -r .role_id <<<"$m")

        if [[ $(jq -r .entity_type <<<"$m") != u ]]; then
            echo "SKIP group $name" >&2
            continue
        fi

        old=$(jq -c --arg n "$name" '.[]|select(.entity_name==$n and .entity_type=="u")' <<<"$members")
        if [[ -z $old ]]; then
            change POST "$ep/members" "$(jq -n --arg n "$name" --argjson r "$role" '{role_id:$r,member_user:{username:$n}}')"
        elif [[ $(jq -r .role_id <<<"$old") != "$role" ]]; then
            change PUT "$ep/members/$(jq -r .id <<<"$old")" "$(jq -n --argjson r "$role" '{role_id:$r}')"
        fi
    done < <(jq -c '.[]' "$d/members.json")
done

echo 'Core import only; extended objects require manual restoration.' >&2
