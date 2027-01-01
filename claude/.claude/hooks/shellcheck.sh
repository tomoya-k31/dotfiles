#!/usr/bin/env bash
set -u

command -v shellcheck >/dev/null 2>&1 || exit 0

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$HOOK_DIR/_common.sh"

file_path=$(extract_shell_file_path) || exit 0

output=$(shellcheck -s bash -x -P SCRIPTDIR --color=never "$file_path" 2>&1)
[ -z "$output" ] && exit 0

jq -n --arg ctx "$output" --arg path "$file_path" '{
  hookSpecificOutput: {
    hookEventName: "PostToolUse",
    additionalContext: ("shellcheck issues in " + $path + ":\n" + $ctx)
  }
}'

exit 0
