#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=sops-common.sh
source "$SCRIPT_DIR/sops-common.sh"
# shellcheck source=setup-sops-key.sh
source "$SCRIPT_DIR/setup-sops-key.sh"

require_encrypted_manifest

TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

echo "Decrypting files..."

while IFS='|' read -r source_path encrypted_path; do
  source_file="$PROJECT_ROOT/$source_path"
  encrypted_file="$PROJECT_ROOT/$encrypted_path"

  if [ ! -f "$encrypted_file" ]; then
    echo "Warning: Encrypted file not found: $encrypted_file"
    continue
  fi

  echo "Checking: $source_path"

  temp_decrypted="$TEMP_DIR/decrypted"
  if ! sops_decrypt_binary "$encrypted_file" "$temp_decrypted"; then
    echo "Error: Failed to decrypt $encrypted_file" >&2
    rm -f "$temp_decrypted"
    continue
  fi

  if [ ! -f "$source_file" ]; then
    echo "Creating source file: $source_file"
    mkdir -p "$(dirname "$source_file")"
    cp "$temp_decrypted" "$source_file"
  elif ! cmp -s "$source_file" "$temp_decrypted"; then
    echo "Encrypted file changed, updating source: $source_file"
    cp "$temp_decrypted" "$source_file"
  fi

  rm -f "$temp_decrypted"
done < <(list_encrypted_files)
