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

echo "Encrypting files..."

while IFS='|' read -r source_path encrypted_path; do
  source_file="$PROJECT_ROOT/$source_path"
  encrypted_file="$PROJECT_ROOT/$encrypted_path"

  if [ ! -f "$source_file" ]; then
    echo "Warning: Source file not found: $source_file"
    continue
  fi

  echo "Checking: $source_path"

  if [ ! -f "$encrypted_file" ]; then
    echo "Creating encrypted file: $encrypted_file"
    mkdir -p "$(dirname "$encrypted_file")"
    sops_encrypt_binary "$source_file" "$encrypted_file"
    echo "✓ Created: $encrypted_file"
    continue
  fi

  temp_decrypted="$TEMP_DIR/decrypted"
  if sops_decrypt_binary "$encrypted_file" "$temp_decrypted"; then
    if ! cmp -s "$source_file" "$temp_decrypted"; then
      echo "Source file changed, updating encrypted version: $encrypted_file"
      sops_encrypt_binary "$source_file" "$encrypted_file"
      echo "✓ Updated: $encrypted_file"
    fi
  else
    echo "Failed to decrypt $encrypted_file, recreating..."
    sops_encrypt_binary "$source_file" "$encrypted_file"
    echo "✓ Recreated: $encrypted_file"
  fi

  rm -f "$temp_decrypted"
done < <(list_encrypted_files)
