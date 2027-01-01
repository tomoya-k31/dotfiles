#!/usr/bin/env bash
set -u

TARGET="${1:-}"
if [[ -z "$TARGET" ]]; then
  echo "usage: $0 <pane-target>" >&2
  exit 1
fi

# Shared with claude/.claude/statusline.sh
CACHE_FILE="${CLAUDE_USAGE_CACHE:-/tmp/claude/statusline-usage-cache.json}"
CACHE_MAX_AGE=300

is_claude_code_pane() {
  local pid
  pid=$(tmux display-message -p -t "$1" '#{pane_pid}' 2>/dev/null)
  [ -n "$pid" ] || return 1
  ps -eo pid=,ppid=,args= 2>/dev/null | awk -v root="$pid" '
    {
      pid = $1
      ppid = $2
      sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "")
      args[pid] = $0
      children[ppid] = children[ppid] " " pid
    }
    END {
      q[1] = root
      seen[root] = 1
      head = 1
      tail = 1
      found = 0
      while (head <= tail) {
        cur = q[head++]
        if (args[cur] ~ /(^|\/| )claude($| |[^a-zA-Z0-9_-])/) {
          found = 1
          break
        }
        n = split(children[cur], ch, " ")
        for (i = 1; i <= n; i++) {
          if (ch[i] != "" && !(ch[i] in seen)) {
            seen[ch[i]] = 1
            q[++tail] = ch[i]
          }
        }
      }
      exit (found ? 0 : 1)
    }
  '
}

get_current_pct_from_cache() {
  [ -f "$CACHE_FILE" ] || {
    printf 'stale'
    return
  }
  local mtime now age
  mtime=$(stat -f %m "$CACHE_FILE" 2>/dev/null || stat -c %Y "$CACHE_FILE" 2>/dev/null)
  now=$(date +%s)
  age=$((now - mtime))
  if [ "$age" -gt "$CACHE_MAX_AGE" ]; then
    printf 'stale'
    return
  fi
  jq -r '.five_hour.utilization // empty' "$CACHE_FILE" 2>/dev/null |
    awk 'NF{printf "%.0f", $1}'
}

# 入力エコー(Enter の改行)と行の折り返しを止め、毎回左上から描画して残りを消す(リサイズ時の reflow 残骸対策)
if [ -t 0 ]; then
  stty_orig=$(stty -g)
  stty -echo -icanon
fi
printf '\033[?7l\033[?25l'
trap 'printf "\033[?7h\033[?25h\n"; [ -n "${stty_orig:-}" ] && stty "$stty_orig"; exit' INT TERM EXIT

i=0
skipped=0
last_state="init"
while true; do
  for ((n = 0; n < 10; n++)); do
    b=$(printf '%*s' "$n" '' | tr ' ' '█')
    e=$(printf '%*s' "$((9 - n))" '' | tr ' ' '░')
    printf '\033[H\033[35m▶\033[0m keepalive [%s%s] %2ds/10  sent: %d  skipped: %d  [%s]\033[J' "$b" "$e" "$n" "$i" "$skipped" "$last_state"
    sleep 1
  done
  if is_claude_code_pane "$TARGET"; then
    pct=$(get_current_pct_from_cache)
    if [ "$pct" = stale ] || [ -z "$pct" ]; then
      last_state="claude (cache stale)"
    else
      last_state="claude current=${pct}%"
      if [ "$pct" -ge 90 ] 2>/dev/null; then
        skipped=$((skipped + 1))
        continue
      fi
    fi
  else
    last_state="other"
  fi
  tmux send-keys -t "$TARGET" Enter
  i=$((i + 1))
done
