# Shared helpers for Claude Code PostToolUse shell hooks.

extract_shell_file_path() {
  local input file_path
  command -v jq >/dev/null 2>&1 || return 1
  input=$(cat)
  file_path=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty' 2>/dev/null)
  [ -n "$file_path" ] && [ -f "$file_path" ] || return 1
  is_shell_file "$file_path" || return 1
  printf '%s' "$file_path"
}

is_shell_file() {
  local f="$1"
  case "$f" in
  *.sh | *.bash | *.bats) return 0 ;;
  *.zsh | *.zshrc | *.zshenv | *.zprofile | *.zlogin | *.zlogout) return 1 ;;
  esac
  head -1 "$f" 2>/dev/null | grep -qE '^#![[:space:]]*([^[:space:]]+/)?(env[[:space:]]+)?(bash|sh|dash|ksh|mksh)([[:space:]]|$)'
}
