#!/usr/bin/env bash

# SOPS Age Private Key (dotfiles) を 1Password から取得する。
# 既に SOPS_AGE_KEY が設定されている場合は再取得をスキップする。
if [ -n "${SOPS_AGE_KEY:-}" ]; then
  # shellcheck disable=SC2317
  return 0 2>/dev/null || exit 0
fi

if ! command -v op >/dev/null 2>&1; then
  echo "Error: 1Password CLI (op) not found" >&2
  exit 1
fi

if ! op account list >/dev/null 2>&1; then
  echo "Error: 1Password CLI not signed in" >&2
  exit 1
fi

age_key=$(op item get "SOPS Age Private Key (dotfiles)" --field 'age_private_key' 2>/dev/null) || true
if [ -z "$age_key" ]; then
  echo "Error: Failed to retrieve SOPS Age Private Key from 1Password" >&2
  exit 1
fi

export SOPS_AGE_KEY="$age_key"
