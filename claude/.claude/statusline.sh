#!/usr/bin/env bash
set -f

input=$(cat)

if [ -z "$input" ]; then
  printf "Claude"
  exit 0
fi

# ── Colors ──────────────────────────────────────────────
blue='\033[38;2;0;153;255m'
orange='\033[38;2;255;176;85m'
green='\033[38;2;0;175;80m'
cyan='\033[38;2;86;182;194m'
red='\033[38;2;255;85;85m'
yellow='\033[38;2;230;200;0m'
white='\033[38;2;220;220;220m'
magenta='\033[38;2;180;140;255m'
dim='\033[2m'
reset='\033[0m'

sep=" ${dim}│${reset} "

# ── Helpers ─────────────────────────────────────────────
color_for_pct() {
  local pct=$1
  if [ "$pct" -ge 90 ]; then
    printf '%s' "$red"
  elif [ "$pct" -ge 70 ]; then
    printf '%s' "$yellow"
  elif [ "$pct" -ge 50 ]; then
    printf '%s' "$orange"
  else
    printf '%s' "$green"
  fi
}

build_bar() {
  local pct=$1
  local width=$2
  [ "$pct" -lt 0 ] 2>/dev/null && pct=0
  [ "$pct" -gt 100 ] 2>/dev/null && pct=100

  local filled=$((pct * width / 100))
  local empty=$((width - filled))
  local bar_color
  bar_color=$(color_for_pct "$pct")

  local filled_str="" empty_str="" i
  for ((i = 0; i < filled; i++)); do filled_str+="●"; done
  for ((i = 0; i < empty; i++)); do empty_str+="○"; done

  printf '%s%s%s%s%s' "$bar_color" "$filled_str" "$dim" "$empty_str" "$reset"
}

format_epoch_time() {
  local epoch=$1
  local style=$2
  [ -z "$epoch" ] || [ "$epoch" = "null" ] || [ "$epoch" = "0" ] && return

  local result=""
  case "$style" in
  time)
    result=$(date -j -r "$epoch" +"%l:%M%p" 2>/dev/null)
    [ -z "$result" ] && result=$(date -d "@$epoch" +"%l:%M%P" 2>/dev/null)
    result=$(echo "$result" | sed 's/^ //; s/\.//g' | tr '[:upper:]' '[:lower:]')
    ;;
  datetime)
    result=$(date -j -r "$epoch" +"%b %-d, %l:%M%p" 2>/dev/null)
    [ -z "$result" ] && result=$(date -d "@$epoch" +"%b %-d, %l:%M%P" 2>/dev/null)
    result=$(echo "$result" | sed 's/  / /g; s/^ //; s/\.//g' | tr '[:upper:]' '[:lower:]')
    ;;
  *)
    result=$(date -j -r "$epoch" +"%b %-d" 2>/dev/null)
    [ -z "$result" ] && result=$(date -d "@$epoch" +"%b %-d" 2>/dev/null)
    result=$(echo "$result" | tr '[:upper:]' '[:lower:]')
    ;;
  esac
  printf "%s" "$result"
}

iso_to_epoch() {
  local iso_str="$1"
  [ -z "$iso_str" ] && return 1
  if [[ "$iso_str" =~ ^[0-9]+$ ]]; then
    echo "$iso_str"
    return 0
  fi

  local epoch
  epoch=$(date -d "${iso_str}" +%s 2>/dev/null)
  if [ -n "$epoch" ]; then
    echo "$epoch"
    return 0
  fi

  local stripped="${iso_str%%.*}"
  stripped="${stripped%%Z}"
  stripped="${stripped%%+*}"
  stripped="${stripped%%-[0-9][0-9]:[0-9][0-9]}"

  if [[ "$iso_str" == *"Z"* ]] || [[ "$iso_str" == *"+00:00"* ]] || [[ "$iso_str" == *"-00:00"* ]]; then
    epoch=$(env TZ=UTC date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null)
    [ -z "$epoch" ] && epoch=$(env TZ=UTC date -d "${stripped/T/ }" +%s 2>/dev/null)
  else
    epoch=$(date -j -f "%Y-%m-%dT%H:%M:%S" "$stripped" +%s 2>/dev/null)
    [ -z "$epoch" ] && epoch=$(date -d "${stripped/T/ }" +%s 2>/dev/null)
  fi

  if [ -n "$epoch" ]; then
    echo "$epoch"
    return 0
  fi

  return 1
}

get_oauth_token() {
  local token="" blob="" creds_file="${HOME}/.claude/.credentials.json"

  if [ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ]; then
    token="$CLAUDE_CODE_OAUTH_TOKEN"
  elif command -v security >/dev/null 2>&1; then
    blob=$(security find-generic-password -s "Claude Code-credentials" -w 2>/dev/null)
    [ -n "$blob" ] && token=$(printf '%s' "$blob" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
  fi

  if [ -z "$token" ] && [ -f "$creds_file" ]; then
    token=$(jq -r '.claudeAiOauth.accessToken // empty' "$creds_file" 2>/dev/null)
  fi

  if [ -z "$token" ] && command -v secret-tool >/dev/null 2>&1; then
    blob=$(timeout 2 secret-tool lookup service "Claude Code-credentials" 2>/dev/null)
    [ -n "$blob" ] && token=$(printf '%s' "$blob" | jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)
  fi

  printf '%s' "$token"
}

format_rate_line() {
  local label="$1" pct="$2" reset_epoch="$3" style="$4" bar_width="$5"
  local reset_str bar pct_color pct_fmt line

  reset_str=$(format_epoch_time "$reset_epoch" "$style")
  bar=$(build_bar "$pct" "$bar_width")
  pct_color=$(color_for_pct "$pct")
  pct_fmt=$(printf "%3d" "$pct")

  line="${white}${label}${reset} ${bar} ${pct_color}${pct_fmt}%${reset}"
  [ -n "$reset_str" ] && line+=" ${dim}⟳${reset} ${white}${reset_str}${reset}"
  printf '%s' "$line"
}

# ── Extract JSON data (single jq call) ──────────────────
US=$'\x1f'
IFS="$US" read -r model_name size input_tokens cache_create cache_read cwd session_start \
  stdin_five_pct five_hour_reset_epoch seven_day_pct seven_day_reset_epoch _ < <(
    printf '%s' "$input" | jq -r '[
    (.model.display_name // "Claude"),
    (.context_window.context_window_size // 200000),
    (.context_window.current_usage.input_tokens // 0),
    (.context_window.current_usage.cache_creation_input_tokens // 0),
    (.context_window.current_usage.cache_read_input_tokens // 0),
    (.cwd // ""),
    (.session.start_time // ""),
    (.rate_limits.five_hour.used_percentage // ""),
    (.rate_limits.five_hour.resets_at // ""),
    (.rate_limits.seven_day.used_percentage // ""),
    (.rate_limits.seven_day.resets_at // "")
  ] | map(. // "" | tostring | gsub("[\r\n\t]"; " ")) | join("\u001f") + "\u001f_"' 2>/dev/null
  )

: "${model_name:=Claude}"
[ "${size:-0}" -eq 0 ] 2>/dev/null && size=200000
current=$((${input_tokens:-0} + ${cache_create:-0} + ${cache_read:-0}))

if [ "$size" -gt 0 ]; then
  pct_used=$((current * 100 / size))
else
  pct_used=0
fi

effort="default"
settings_path="$HOME/.claude/settings.json"
if [ -f "$settings_path" ]; then
  effort=$(jq -r '.effortLevel // "default"' "$settings_path" 2>/dev/null)
fi

# ── LINE 1: Model │ Context % │ Directory (branch) │ Session │ Effort ──
pct_color=$(color_for_pct "$pct_used")
[ -z "$cwd" ] && cwd=$(pwd)
dirname=$(basename "$cwd")

git_branch=""
git_dirty=""
if git -C "$cwd" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git_branch=$(git -C "$cwd" symbolic-ref --short HEAD 2>/dev/null)
  if [ -n "$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)" ]; then
    git_dirty="*"
  fi
fi

session_duration=""
if [ -n "$session_start" ]; then
  start_epoch=$(iso_to_epoch "$session_start")
  if [ -n "$start_epoch" ]; then
    now_epoch=$(date +%s)
    elapsed=$((now_epoch - start_epoch))
    if [ "$elapsed" -ge 3600 ]; then
      session_duration="$((elapsed / 3600))h$(((elapsed % 3600) / 60))m"
    elif [ "$elapsed" -ge 60 ]; then
      session_duration="$((elapsed / 60))m"
    else
      session_duration="${elapsed}s"
    fi
  fi
fi

skip_perms=""
parent_cmd=$(ps -o args= -p "$PPID" 2>/dev/null)
if [[ "$parent_cmd" == *"--dangerously-skip-permissions"* ]]; then
  skip_perms="⚡  "
fi

line1="${blue}${model_name}${reset}"
line1+="${sep}"
line1+="✍️ ${pct_color}${pct_used}%${reset}"
line1+="${sep}"
line1+="${skip_perms}${cyan}${dirname}${reset}"
if [ -n "$git_branch" ]; then
  line1+=" ${green}(${git_branch}${red}${git_dirty}${green})${reset}"
fi
if [ -n "$session_duration" ]; then
  line1+="${sep}"
  line1+="${dim}⏱ ${reset}${white}${session_duration}${reset}"
fi
line1+="${sep}"
case "$effort" in
high) line1+="${magenta}● ${effort}${reset}" ;;
medium) line1+="${dim}◑ ${effort}${reset}" ;;
low) line1+="${dim}◔ ${effort}${reset}" ;;
*) line1+="${dim}◑ ${effort}${reset}" ;;
esac

# ── Rate limits from stdin (primary) ───────────────────
has_stdin_rates=false
five_hour_pct=""

if [ -n "$stdin_five_pct" ]; then
  has_stdin_rates=true
  five_hour_pct=$(printf "%.0f" "$stdin_five_pct")
  if [ -n "$seven_day_pct" ]; then
    seven_day_pct=$(printf "%.0f" "$seven_day_pct")
  fi
fi

# ── Fallback: API call (cached; shared with tmux keepalive.sh) ──
cache_file="${CLAUDE_USAGE_CACHE:-/tmp/claude/statusline-usage-cache.json}"
cache_max_age=60
mkdir -p "$(dirname "$cache_file")"

usage_data=""
extra_enabled="false"
extra_pct=""
extra_used=""
extra_limit=""

if ! $has_stdin_rates; then
  needs_refresh=true

  if [ -f "$cache_file" ]; then
    cache_mtime=$(stat -c %Y "$cache_file" 2>/dev/null || stat -f %m "$cache_file" 2>/dev/null)
    now=$(date +%s)
    cache_age=$((now - cache_mtime))
    if [ "$cache_age" -lt "$cache_max_age" ]; then
      needs_refresh=false
      usage_data=$(cat "$cache_file" 2>/dev/null)
    fi
  fi

  if $needs_refresh; then
    token=$(get_oauth_token)
    if [ -n "$token" ]; then
      response=$(curl -s --max-time 5 \
        -H "Accept: application/json" \
        -H "Content-Type: application/json" \
        -H "Authorization: Bearer $token" \
        -H "anthropic-beta: oauth-2025-04-20" \
        -H "User-Agent: claude-code/2.1.34" \
        "https://api.anthropic.com/api/oauth/usage" 2>/dev/null)
      if [ -n "$response" ] && printf '%s' "$response" | jq -e '.five_hour' >/dev/null 2>&1; then
        usage_data="$response"
        printf '%s\n' "$response" >"$cache_file"
      fi
    fi
    if [ -z "$usage_data" ] && [ -f "$cache_file" ]; then
      usage_data=$(cat "$cache_file" 2>/dev/null)
    fi
  fi

  if [ -n "$usage_data" ] && printf '%s' "$usage_data" | jq -e . >/dev/null 2>&1; then
    IFS="$US" read -r five_hour_raw five_hour_reset_iso seven_day_raw seven_day_reset_iso \
      extra_enabled extra_pct_raw extra_used_raw extra_limit_raw _ < <(
        printf '%s' "$usage_data" | jq -r '[
        (.five_hour.utilization // 0),
        (.five_hour.resets_at // ""),
        (.seven_day.utilization // 0),
        (.seven_day.resets_at // ""),
        (.extra_usage.is_enabled // false),
        (.extra_usage.utilization // 0),
        (.extra_usage.used_credits // 0),
        (.extra_usage.monthly_limit // 0)
      ] | map(. // "" | tostring | gsub("[\r\n\t]"; " ")) | join("\u001f") + "\u001f_"' 2>/dev/null
      )
    five_hour_pct=$(printf "%.0f" "${five_hour_raw:-0}")
    five_hour_reset_epoch=$(iso_to_epoch "$five_hour_reset_iso")
    seven_day_pct=$(printf "%.0f" "${seven_day_raw:-0}")
    seven_day_reset_epoch=$(iso_to_epoch "$seven_day_reset_iso")
    extra_pct=$(printf "%.0f" "${extra_pct_raw:-0}")
    extra_used=$(awk -v v="${extra_used_raw:-0}" 'BEGIN{printf "%.2f", v/100}')
    extra_limit=$(awk -v v="${extra_limit_raw:-0}" 'BEGIN{printf "%.2f", v/100}')
  fi
else
  existing_extra='null'
  if [ -f "$cache_file" ]; then
    usage_data=$(cat "$cache_file" 2>/dev/null)
    if [ -n "$usage_data" ] && printf '%s' "$usage_data" | jq -e . >/dev/null 2>&1; then
      IFS="$US" read -r extra_enabled extra_pct_raw extra_used_raw extra_limit_raw existing_extra _ < <(
        printf '%s' "$usage_data" | jq -r '[
          (.extra_usage.is_enabled // false),
          (.extra_usage.utilization // 0),
          (.extra_usage.used_credits // 0),
          (.extra_usage.monthly_limit // 0),
          ((.extra_usage // null) | tojson)
        ] | map(tostring | gsub("[\r\n\t]"; " ")) | join("\u001f") + "\u001f_"' 2>/dev/null
      )
      [ -z "$existing_extra" ] && existing_extra='null'
      extra_pct=$(printf "%.0f" "${extra_pct_raw:-0}")
      extra_used=$(awk -v v="${extra_used_raw:-0}" 'BEGIN{printf "%.2f", v/100}')
      extra_limit=$(awk -v v="${extra_limit_raw:-0}" 'BEGIN{printf "%.2f", v/100}')
    fi
  fi
  printf '%s' "$input" | jq --argjson extra "$existing_extra" '{
    five_hour: {utilization: .rate_limits.five_hour.used_percentage, resets_at: .rate_limits.five_hour.resets_at},
    seven_day: {utilization: .rate_limits.seven_day.used_percentage, resets_at: .rate_limits.seven_day.resets_at},
    extra_usage: $extra
  }' >"$cache_file" 2>/dev/null
fi

# ── Rate limit lines ────────────────────────────────────
rate_lines=""
bar_width=10

if [ -n "$five_hour_pct" ]; then
  rate_lines+=$(format_rate_line "current" "$five_hour_pct" "$five_hour_reset_epoch" "time" "$bar_width")
fi

if [ -n "$seven_day_pct" ]; then
  [ -n "$rate_lines" ] && rate_lines+="\n"
  rate_lines+=$(format_rate_line "weekly " "$seven_day_pct" "$seven_day_reset_epoch" "datetime" "$bar_width")
fi

if [ "$extra_enabled" = "true" ] && [ -n "$usage_data" ]; then
  extra_bar=$(build_bar "$extra_pct" "$bar_width")
  extra_pct_color=$(color_for_pct "$extra_pct")

  extra_reset=$(date -v+1m -v1d +"%b %-d" 2>/dev/null | tr '[:upper:]' '[:lower:]')
  if [ -z "$extra_reset" ]; then
    extra_reset=$(date -d "$(date +%Y-%m-01) +1 month" +"%b %-d" 2>/dev/null | tr '[:upper:]' '[:lower:]')
  fi

  [ -n "$rate_lines" ] && rate_lines+="\n"
  rate_lines+="${white}extra${reset}   ${extra_bar} ${extra_pct_color}\$${extra_used}${dim}/${reset}${white}\$${extra_limit}${reset} ${dim}⟳${reset} ${white}${extra_reset}${reset}"
fi

# ── Output ──────────────────────────────────────────────
printf "%b" "$line1"
[ -n "$rate_lines" ] && printf "\n\n%b" "$rate_lines"

exit 0
