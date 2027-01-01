#!/usr/bin/env bash
# prompt-history — Claude Code interaction log explorer
#
# Search past user_prompts captured by the interaction-logger plugin. Reads
# every ~/.claude/logs/interactions-*.jsonl into an in-tmpdir DuckDB, then
# opens a 3-stage fzf picker (cwd → session → user_prompt). The chosen
# prompt's full text is copied to the macOS clipboard via pbcopy.
#
# Companion (future): prompt-snippet.sh — searches curated/saved prompt snippets.
#
# Designed to be launched either from a normal terminal:
#   $ ~/.config/tmux/prompt-history.sh
# or from a tmux popup (see tmux.conf bind-key H).
#
# Pass "search" as the first arg to skip the cwd/session drill-down and
# instead keyword-search every user_prompt across all cwd/session at once
# (see tmux.conf bind-key K):
#   $ ~/.config/tmux/prompt-history.sh search
#
# Requirements: duckdb, fzf, jq, pbcopy (all available on the user's mac).
#
# Internal subcommands (used by fzf --preview):
#   __stage1 <query> / __search <query>         (used by fzf change:reload)
#   __preview_cwd <cwd> [query]
#   __preview_session <session_id>
#   __preview_prompt <ts>                       (reads PHIST_SEL_SESSION from env)
#   __preview_prompt_global <session_id> <ts>   (used by the "search" mode)
set -euo pipefail

LOG_DIR="${HOME}/.claude/logs"
PHIST_SCRIPT="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
export PHIST_SCRIPT

# Double single-quotes for safe SQL string interpolation.
sql_esc() { printf "%s" "${1//\'/\'\'}"; }

# Run a query against the cached DB. Stdin = SQL, stdout = JSON array.
duck_json() {
  duckdb "${PHIST_DB:?PHIST_DB not exported}" -json 2>/dev/null
}

# Markdown highlighter for fzf preview panes. bat 前提（依存チェック済み）。
# tmux popup / fzf と同じ Catppuccin Mocha テーマで色を統一する。
md_highlight() {
  bat --language=md --theme='Catppuccin Mocha' \
    --color=always --style=plain --paging=never
}

# Shared SQL snippet for flattening multiline prompts to single-line TSV previews.
SINGLE_LINE_PROMPT_SQL="regexp_replace(replace(prompt, chr(9), ' '), chr(10) || '|' || chr(13), ' ⏎ ', 'g')"

# Shared jq helper to shorten $HOME paths (~/.../parent/repo).
# shellcheck disable=SC2016
ABBREV_CWD_JQ='
  def abbrev_cwd:
    (if ($home | length) > 0 and (. == $home or startswith($home + "/"))
       then "~" + .[$home | length :]
       else . end) as $h
    | ($h | split("/")) as $parts
    | (if ($parts[0] // "") == "~" then "~" else "" end) as $prefix
    | ($parts[1:]) as $segs
    | if ($segs | length) <= 2 then $h
      else $prefix + "/.../" + ($segs[-2:] | join("/"))
      end;
'

# Build AND-joined SQL filter clauses for space-separated query terms.
# mode: "stage1" | "search" | "prompt"
build_term_where() {
  local mode="$1" query="${2:-}"
  local where="" term t terms=()
  read -ra terms <<<"$query"
  for term in ${terms[@]+"${terms[@]}"}; do
    t=$(sql_esc "$term")
    case "$mode" in
    stage1)
      where+="
  AND (contains(lower(cwd), lower('${t}'))
       OR cwd IN (SELECT cwd FROM events WHERE event = 'user_prompt'
                  AND contains(lower(prompt), lower('${t}'))))"
      ;;
    search)
      where+="
  AND (contains(lower(prompt), lower('${t}'))
       OR contains(lower(coalesce(cwd, '')), lower('${t}')))"
      ;;
    prompt)
      where+=" AND contains(lower(prompt), lower('${t}'))"
      ;;
    esac
  done
  printf '%s' "$where"
}

# Fetch the full prompt text for (session_id, ts) from DuckDB.
fetch_prompt_text() {
  local session_esc ts_esc sql
  session_esc=$(sql_esc "$1")
  ts_esc=$(sql_esc "$2")
  sql=$(
    cat <<SQL
SELECT prompt FROM events
WHERE session_id = '${session_esc}'
  AND ts = '${ts_esc}'
  AND event = 'user_prompt'
LIMIT 1;
SQL
  )
  printf '%s\n' "$sql" | duck_json | jq -r '.[0].prompt // empty'
}

preview_prompt() {
  local text
  text=$(fetch_prompt_text "$1" "$2")
  printf '%s\n' "${text:-_(not found)_}" | md_highlight
}

# Fetch the full prompt text for (session_id, ts), copy it to the clipboard,
# and show a brief confirmation. Shared by the 3-stage flow and search mode.
copy_prompt_by_session_ts() {
  local session="$1" ts="$2"
  local full bytes
  full=$(fetch_prompt_text "$session" "$ts")
  if [[ -z "$full" ]]; then
    printf 'prompt-history:failed to fetch full prompt for ts=%s\n' "$ts" >&2
    exit 1
  fi
  printf '%s' "$full" | pbcopy
  bytes=$(printf '%s' "$full" | wc -c | tr -d ' ')
  printf '\n✓ copied to clipboard (%s bytes)  ts=%s\n' "$bytes" "$ts"
  # Brief pause so the user sees the confirmation when launched in a tmux popup
  # (popup auto-closes when the script exits).
  read -r -t 1.2 -n 1 _ || true
}

# fzf 共通オプション (Catppuccin Mocha)。各 stage は --border-label / --header /
# --preview / --with-nth だけ差し替えて呼ぶ。色はすべて 16進指定。
fzf_common_opts=(
  --layout=reverse
  --border=rounded
  --border-label-pos=3
  --preview-window=right:55%:wrap:border-rounded
  --preview-label=' preview '
  --preview-label-pos=3
  --prompt='❯ '
  --pointer='▸'
  --marker='✓'
  --info=inline-right
  --separator='─'
  --scrollbar='│'
  --color=fg:#cdd6f4
  --color=bg:-1
  --color=hl:#74c7ec
  --color=fg+:#cdd6f4
  --color=bg+:#313244
  --color=hl+:#89dceb
  --color=border:#cba6f7
  --color=label:#b4befe
  --color=prompt:#f5c2e7
  --color=pointer:#b4befe
  --color=marker:#f5c2e7
  --color=header:#74c7ec
  --color=info:#a6adc8
  --color=spinner:#74c7ec
  --color=separator:#45475a
  --color=preview-bg:-1
  --color=preview-border:#585b70
  --color=preview-label:#b4befe
)

# Stage 1 の行を出力する。引数 $1 = fzf のクエリ。空白区切りの各語について
# 「完全 cwd に含まれる」または「その cwd の user_prompt 本文に含まれる」
# cwd だけに絞る（AND・大小無視）。fzf の change:reload から呼ばれる。
stage1_lines() {
  local where stage1_sql
  where=$(build_term_where stage1 "${1:-}")
  stage1_sql=$(
    cat <<SQL
SELECT
    cwd,
    COUNT(*) FILTER (WHERE event = 'user_prompt') AS prompts,
    COUNT(DISTINCT session_id) AS sessions,
    MAX(ts) AS last_active
FROM events
WHERE cwd IS NOT NULL${where}
GROUP BY cwd
ORDER BY last_active ASC;
SQL
  )
  # 表示行は「整形済み1列 ＋ TAB ＋ 完全cwd」に。fzf は1列目のみ表示し、
  # 選択時は2列目（隠し列）から完全 cwd を取り出す。
  printf '%s\n' "$stage1_sql" | duck_json | jq -r --arg home "$HOME" "${ABBREV_CWD_JQ}"'
    .[] | [(.cwd | abbrev_cwd), (.prompts|tostring), (.sessions|tostring), .last_active, .cwd] | @tsv
  ' | awk -F'\t' '
    BEGIN {
      hdr[1] = "cwd"; hdr[2] = "prompts"; hdr[3] = "sessions"; hdr[4] = "last_active"
      for (i = 1; i <= 4; i++) w[i] = length(hdr[i])
    }
    { rows[NR] = $0
      for (i = 1; i <= 4; i++) {
        L = length($i); if (L > w[i]) w[i] = L
      }
    }
    END {
      printf "%-*s  %*s  %*s  %-*s\n", \
        w[1], hdr[1], w[2], hdr[2], w[3], hdr[3], w[4], hdr[4]
      for (n = 1; n <= NR; n++) {
        split(rows[n], f, "\t")
        printf "%-*s  %*s  %*s  %-*s\t%s\n", \
          w[1], f[1], w[2], f[2], w[3], f[3], w[4], f[4], f[5]
      }
    }'
}

# Search モードの行を出力する。引数 $1 = fzf のクエリ。空白区切りの各語が
# プロンプト本文または完全 cwd に含まれる user_prompt だけに絞る（AND・大小無視）。
# fzf は非表示列を検索しないため、全文検索は SQL 側で行う。
search_lines() {
  local where search_sql
  where=$(build_term_where search "${1:-}")
  search_sql=$(
    cat <<SQL
SELECT
    ts,
    cwd,
    session_id,
    LEFT(${SINGLE_LINE_PROMPT_SQL}, 200) AS preview
FROM events
WHERE event = 'user_prompt'${where}
ORDER BY ts DESC;
SQL
  )
  printf '%s\n' "$search_sql" | duck_json | jq -r --arg home "$HOME" "${ABBREV_CWD_JQ}"'
    .[] | [.ts, ((.cwd // "") | abbrev_cwd), (.session_id[0:8]), .preview, .session_id] | @tsv
  '
}

# ────────────────────────────────────────────────────────────
# fzf preview callbacks
# ────────────────────────────────────────────────────────────
case "${1:-}" in
__stage1)
  stage1_lines "${2:-}"
  exit 0
  ;;
__search)
  search_lines "${2:-}"
  exit 0
  ;;
__preview_cwd)
  cwd_esc=$(sql_esc "${2:-}")
  kw_query="${3:-}"
  kw_where=$(build_term_where prompt "$kw_query")
  sql=$(
    cat <<SQL
SELECT
    cwd,
    COUNT(DISTINCT session_id) AS sessions,
    COUNT(*) FILTER (WHERE event = 'user_prompt') AS prompts,
    MIN(ts) AS first_ts,
    MAX(ts) AS last_ts,
    (SELECT string_agg(
        '• ' || ${SINGLE_LINE_PROMPT_SQL},
        chr(10) || chr(10))
     FROM (SELECT prompt FROM events
           WHERE cwd = '${cwd_esc}' AND event = 'user_prompt'${kw_where}
           ORDER BY ts DESC LIMIT 5)) AS recent
FROM events
WHERE cwd = '${cwd_esc}'
GROUP BY cwd;
SQL
  )
  printf '%s\n' "$sql" | duck_json | jq -r --arg kw "$kw_query" '
.[] | "**cwd:**      \(.cwd)
**sessions:** \(.sessions)
**prompts:**  \(.prompts)
**first:**    \(.first_ts)
**last:**     \(.last_ts)

### latest 5 prompts" + (if ($kw | length) > 0 then " matching: " + $kw else "" end) + "

\(.recent // "_(none)_")"' | md_highlight
  exit 0
  ;;
__preview_session)
  session_esc=$(sql_esc "${2:-}")
  sql=$(
    cat <<SQL
SELECT
    session_id,
    MIN(ts) AS started,
    MAX(ts) AS ended,
    COUNT(*) AS events,
    COUNT(*) FILTER (WHERE event = 'user_prompt') AS prompts,
    (SELECT prompt FROM events
     WHERE session_id = '${session_esc}' AND event = 'user_prompt'
     ORDER BY ts LIMIT 1) AS first_prompt
FROM events
WHERE session_id = '${session_esc}'
GROUP BY session_id;
SQL
  )
  printf '%s\n' "$sql" | duck_json | jq -r '
.[] | "**session:**  \(.session_id)
**started:**  \(.started)
**ended:**    \(.ended)
**events:**   \(.events)
**prompts:**  \(.prompts)

### first user_prompt

\(.first_prompt // "_(none)_")"' | md_highlight
  exit 0
  ;;
__preview_prompt)
  preview_prompt "${PHIST_SEL_SESSION:?PHIST_SEL_SESSION not set}" "${2:-}"
  exit 0
  ;;
__preview_prompt_global)
  preview_prompt "${2:-}" "${3:-}"
  exit 0
  ;;
esac

# ────────────────────────────────────────────────────────────
# Main entry
# ────────────────────────────────────────────────────────────
for bin in duckdb fzf jq pbcopy bat; do
  command -v "$bin" >/dev/null || {
    printf 'prompt-history:required command not found: %s\n' "$bin" >&2
    exit 1
  }
done

shopt -s nullglob
log_files=("${LOG_DIR}"/interactions-*.jsonl)
shopt -u nullglob
if ((${#log_files[@]} == 0)); then
  printf 'prompt-history:no log files in %s/interactions-*.jsonl\n' "$LOG_DIR" >&2
  exit 1
fi

TMPDIR_PHIST=$(mktemp -d -t phist.XXXXXX)
cleanup() {
  rm -rf "$TMPDIR_PHIST"
  # duckdb only writes ~/.duckdb_history in interactive mode (we never are),
  # but scrub an empty leftover just in case.
  if [[ -f "$HOME/.duckdb_history" && ! -s "$HOME/.duckdb_history" ]]; then
    rm -f "$HOME/.duckdb_history"
  fi
}
trap cleanup EXIT
PHIST_DB="${TMPDIR_PHIST}/events.duckdb"
export PHIST_DB

# Build the cache once; preview subshells reuse the same DB file.
build_sql=$(
  cat <<SQL
SET temp_directory = '${TMPDIR_PHIST}/dtmp';
CREATE TABLE events AS
SELECT * FROM read_json_auto(
    '${LOG_DIR}/interactions-*.jsonl',
    format = 'newline_delimited',
    union_by_name = true,
    ignore_errors = true
);
SQL
)
printf '%s\n' "$build_sql" | duckdb "$PHIST_DB" >/dev/null

TAB=$'\t'

# ────── Search mode: keyword search across all cwd/session ──────
# `prompt-history.sh search` skips the cwd/session drill-down entirely and
# lists every user_prompt at once (newest first). The query is matched as
# substrings against the full prompt text / cwd in SQL (see search_lines).
if [[ "${1:-}" == "search" ]]; then
  sel=$(search_lines "" | fzf \
    "${fzf_common_opts[@]}" \
    --border-label=' ✨ Prompt History · keyword search (all cwd / session) ' \
    --delimiter="$TAB" \
    --with-nth=1,2,3,4 \
    --header='started │ cwd │ session │ preview — type = filter by prompt keyword / repo path · Enter = copy' \
    --disabled \
    --bind="change:reload(\"$PHIST_SCRIPT\" __search {q})" \
    --preview="\"$PHIST_SCRIPT\" __preview_prompt_global {5} {1}" || true)
  [[ -z "$sel" ]] && exit 0
  TS=${sel%%"$TAB"*}
  SESSION=${sel##*"$TAB"}
  copy_prompt_by_session_ts "$SESSION" "$TS"
  exit 0
fi

# ────── Stage 1: cwd ──────
# クエリは fzf の fuzzy ではなく SQL で絞り込む（完全 cwd ＋ プロンプト本文が対象）。
sel=$(stage1_lines "" | fzf \
  "${fzf_common_opts[@]}" \
  --border-label=' ✨ Prompt History · 1/3 cwd ' \
  --delimiter="$TAB" \
  --with-nth=1 \
  --header-lines=1 \
  --header='type = filter by repo path / prompt keyword · Esc to abort' \
  --disabled \
  --bind="change:reload(\"$PHIST_SCRIPT\" __stage1 {q})" \
  --preview="\"$PHIST_SCRIPT\" __preview_cwd {2} {q}" || true)
[[ -z "$sel" ]] && exit 0
CWD=${sel#*"$TAB"}
cwd_esc=$(sql_esc "$CWD")

# ────── Stage 2: session ──────
stage2_sql=$(
  cat <<SQL
SELECT
    session_id,
    MIN(ts) AS started,
    COUNT(*) FILTER (WHERE event = 'user_prompt') AS prompts,
    COUNT(*) AS events
FROM events
WHERE cwd = '${cwd_esc}'
GROUP BY session_id
ORDER BY started ASC;
SQL
)
stage2_lines=$(printf '%s\n' "$stage2_sql" | duck_json | jq -r '.[] | [.session_id, .started, (.prompts|tostring), (.events|tostring)] | @tsv')
sel=$(printf '%s\n' "$stage2_lines" | fzf \
  "${fzf_common_opts[@]}" \
  --border-label=" ✨ Prompt History · 2/3 session in $CWD " \
  --delimiter="$TAB" \
  --with-nth=2,3,4,1 \
  --header='started │ prompts │ events │ session_id' \
  --preview="\"$PHIST_SCRIPT\" __preview_session {1}" || true)
[[ -z "$sel" ]] && exit 0
SESSION=${sel%%"$TAB"*}
session_esc=$(sql_esc "$SESSION")
export PHIST_SEL_SESSION="$SESSION"

# ────── Stage 3: user_prompt ──────
stage3_sql=$(
  cat <<SQL
SELECT
    ts,
    LEFT(${SINGLE_LINE_PROMPT_SQL}, 240) AS preview
FROM events
WHERE session_id = '${session_esc}'
  AND event = 'user_prompt'
ORDER BY ts;
SQL
)
stage3_lines=$(printf '%s\n' "$stage3_sql" | duck_json | jq -r '.[] | [.ts, .preview] | @tsv')
sel=$(printf '%s\n' "$stage3_lines" | fzf \
  "${fzf_common_opts[@]}" \
  --border-label=" ✨ Prompt History · 3/3 prompts " \
  --delimiter="$TAB" \
  --with-nth=1,2 \
  --header='Enter = copy to clipboard' \
  --preview="\"$PHIST_SCRIPT\" __preview_prompt {1}" || true)
[[ -z "$sel" ]] && exit 0
TS=${sel%%"$TAB"*}
copy_prompt_by_session_ts "$SESSION" "$TS"
