#!/usr/bin/env bash
set -u

command -v shfmt >/dev/null 2>&1 || exit 0

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=_common.sh
source "$HOOK_DIR/_common.sh"

file_path=$(extract_shell_file_path) || exit 0

shfmt -w -i 2 "$file_path" 2>/dev/null
exit 0
