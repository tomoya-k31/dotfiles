#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=sops-common.sh
source "$SCRIPT_DIR/sops-common.sh"

GITIGNORE_FILE="$PROJECT_ROOT/.gitignore"
SECTION_START="## Encrypted files - managed by encrypted-files.json ##"
SECTION_END="## End encrypted files ##"

require_encrypted_manifest

tmp_out=$(mktemp)
tmp_entries=$(mktemp)
trap 'rm -f "$tmp_out" "$tmp_entries"' EXIT

jq -r '.[].source' "$ENCRYPTED_MANIFEST" >"$tmp_entries"

if [ -f "$GITIGNORE_FILE" ]; then
  awk -v start="$SECTION_START" -v end="$SECTION_END" -v entries_file="$tmp_entries" '
    function print_entries(  line) {
      while ((getline line < entries_file) > 0) {
        print line
      }
      close(entries_file)
    }
    $0 == start {
      print start
      print_entries()
      skip = 1
      replaced = 1
      next
    }
    skip && $0 == end {
      print end
      skip = 0
      next
    }
    !skip {
      print
    }
    END {
      if (!replaced) {
        if (NR > 0) {
          print ""
        }
        print start
        print_entries()
        print end
      }
    }
  ' "$GITIGNORE_FILE" >"$tmp_out"
else
  {
    echo "$SECTION_START"
    cat "$tmp_entries"
    echo "$SECTION_END"
  } >"$tmp_out"
fi

mv "$tmp_out" "$GITIGNORE_FILE"
rm -f "$tmp_entries"
trap - EXIT

echo ".gitignore updated with encrypted files from encrypted-files.json"
