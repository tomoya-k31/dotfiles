#!/usr/bin/env bash
# Shared helpers for SOPS-encrypted dotfiles management.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
ENCRYPTED_MANIFEST="$PROJECT_ROOT/encrypted-files.json"

require_encrypted_manifest() {
  if [ ! -f "$ENCRYPTED_MANIFEST" ]; then
    echo "Error: encrypted-files.json not found at $ENCRYPTED_MANIFEST" >&2
    return 1
  fi
}

list_encrypted_files() {
  jq -r '.[] | "\(.source)|\(.encrypted)"' "$ENCRYPTED_MANIFEST"
}

sops_decrypt_binary() {
  local encrypted_file="$1" output_file="$2"
  sops -d --input-type binary --output-type binary "$encrypted_file" >"$output_file" 2>/dev/null
}

sops_encrypt_binary() {
  local source_file="$1" encrypted_file="$2"
  sops -e --input-type binary --output-type binary "$source_file" >"$encrypted_file"
}
