## Functions

# fzf (Ctrl+T: ファイル検索)
export FZF_CTRL_T_COMMAND="fd --type f --max-depth 8"
export FZF_CTRL_T_OPTS="
    --select-1 --exit-0
    --tmux 80%
    --bind 'ctrl-l:execute(tmux splitw -h -- nvim {})'
    --bind '>:reload($FZF_CTRL_T_COMMAND -H -E .git)'
    --bind '<:reload($FZF_CTRL_T_COMMAND)'
    --preview 'bat -r :100 --color=always --style=header,grid {}'"

# fzf (Ctrl+F,Ctrl+F: ディレクトリ/ファイル検索 - dotfile含む)
export FZF_ALT_C_COMMAND=$(cat <<"EOF"
( (type fd > /dev/null) &&
  fd --hidden --max-depth 8 \
    --strip-cwd-prefix \
    --exclude '.git' \
    --exclude 'node_modules' ) \
  || find . -maxdepth 8 -not -path '*/.git/*' -not -path '*/node_modules/*' -print 2> /dev/null
EOF
)

function fzf-cd-widget() {
    local current_input="${LBUFFER}"
    local selected
    selected=$(eval "$FZF_ALT_C_COMMAND" | \
        fzf --reverse \
            --select-1 --exit-0 \
            --tmux 80% \
            --bind "tab:replace-query" \
            --preview '$ZDOTDIR/bin/fzf-preview {}'
    )

    if [[ -n "$selected" ]]; then
        LBUFFER="$current_input${(q)selected}"
        zle redisplay
    fi
}
bindkey '^f^f' fzf-cd-widget
