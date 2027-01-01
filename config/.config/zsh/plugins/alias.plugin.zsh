### ls-colors
# export LS_COLORS="di=01;34:ln=01;36:pi=40;33:so=01;35:do=01;35:bd=40;33;01:cd=40;33;01:or=01;05;37;41:mi=01;05;37;41:su=37;41:sg=30;43:tw=30;42:ow=34;42:st=37;44:ex=01;32"

# confirm commands
alias rm='rm -i'
alias cp='cp -i'
alias mv='mv -i'

# vi
alias vi='nvim'
alias vim='nvim'

# eza
alias ls='eza -g --icons'
alias la='eza -lTHhag -L1 --icons --time-style=relative'
alias ll='eza -lTHhg -L1 --icons --time-style=relative'
alias tree='eza --group-directories-first --git --icons --tree'

# bat
export MANPAGER="sh -c 'col -bx | bat --color=always --language=man --plain'"
export BAT_THEME="Dracula"
export BAT_STYLE="numbers,changes,header"

# httpie
alias https='http --default-scheme=https'

# ai tools
# Read .env.tpl (Dev vault only) via the agent op wrapper (service account token from
# Keychain, falls back to the app prompt if missing); the token is not passed to the target command.
_cc_op_run() {
  ~/.claude/bin/op run --no-masking --env-file="$HOME/.claude/.env.tpl" -- env -u OP_SERVICE_ACCOUNT_TOKEN "$@"
}

alias cc='_cc_op_run claude'
alias cc-yolo='cc --enable-auto-mode'
alias cc-discord='cc --channels plugin:discord@claude-plugins-official --dangerously-skip-permissions'
alias claude-yolo='claude --enable-auto-mode'
alias cc-alt='CLAUDE_CONFIG_DIR="$HOME/.claude-alt" cc --enable-auto-mode'

# oc-go-cc (port 3456 matches config/.config/oc-go-cc/config.json)
cc-go() {
  (
    local started=0
    if [[ "$(oc-go-cc status 2>&1)" == *"not running"* ]]; then
      _cc_op_run oc-go-cc serve -b || exit 1
      started=1
    fi
    trap '(( started )) && oc-go-cc stop >/dev/null 2>&1' EXIT INT TERM
    ANTHROPIC_BASE_URL=http://127.0.0.1:3456 ANTHROPIC_AUTH_TOKEN=unused \
      _cc_op_run claude "$@"
  )
}
