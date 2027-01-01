# ~/.zshenv

### locale ###
unsetopt GLOBAL_RCS
# export LANG='ja_JP.UTF-8'
export LANG="en_US.UTF-8"
export LESSCHARSET='utf-8'
export TERM_LANG='UTF-8'
export LANGUAGE='en_US.UTF-8'
export LC_ALL='en_US.UTF-8'
export LC_CTYPE='en_US.UTF-8'

# XDG Base Directory仕様のユーザ設定ファイルディレクトリ
export XDG_DATA_HOME=$HOME/.local/share
export XDG_CONFIG_HOME=$HOME/.config
export XDG_STATE_HOME=$HOME/.local/state
export XDG_CACHE_HOME=$HOME/.cache

# GLOBAL_RCS 無効で /etc/zprofile (path_helper) が走らないため明示する。
# 古い kubectl 等が Homebrew 版より優先されないよう末尾に append する。
export PATH="$PATH:/usr/local/bin"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/.local/share/mise/shims:$PATH"

### zsh ###
# Set ZDOTDIR to the location of the dotfiles repository
export ZDOTDIR="$XDG_CONFIG_HOME/zsh"

### Rust ###
export RUST_BACKTRACE=1
export RUSTUP_HOME="$XDG_DATA_HOME/rustup"
export CARGO_HOME="$XDG_DATA_HOME/cargo"
[[ -f "$XDG_DATA_HOME/cargo/env" ]] && source "$XDG_DATA_HOME/cargo/env"

### Go ###
export GOPATH="$XDG_DATA_HOME/go"

### Deno ###
export DENO_INSTALL="$XDG_DATA_HOME/deno"
export DENO_INSTALL_ROOT="$DENO_INSTALL"

### Bun ###
export BUN_INSTALL="$HOME/.bun"
[[ -d "$BUN_INSTALL/bin" ]] && export PATH="$BUN_INSTALL/bin:$PATH"

### Node ecosystem (XDG override) ###
# npm は XDG 非対応のため userconfig パスを env で上書き
export NPM_CONFIG_USERCONFIG="$XDG_CONFIG_HOME/npm/npmrc"

### Java ###
export SDKMAN_DIR="$XDG_DATA_HOME/sdkman"

### k8s ###
export KREW_ROOT="$XDG_DATA_HOME/krew"
export PATH="${KREW_ROOT}/bin:$PATH"

### Docker ###
# Docker Desktop は PATH を .bash_profile にしか追記しないため zsh 側はここで補う。
# kubectl の symlink も含むので、mise / krew を優先させるため末尾に append する。
[[ -d "$HOME/.docker/bin" ]] && export PATH="$PATH:$HOME/.docker/bin"

### Rex ###
# Rex 内では Rex が渡す REX_BIN_DIR を優先し、外ではアプリ同梱の CLI を使う。
for _rex_bin in "${REX_BIN_DIR:-}" "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS"; do
  [[ -d "$_rex_bin" ]] && export PATH="$PATH:$_rex_bin"
done
unset _rex_bin

### Python ###
if [[ -f "$XDG_DATA_HOME/rye/env" ]]; then
  export RYE_HOME="$XDG_DATA_HOME/rye"
  source "$RYE_HOME/env"
fi

### Ansible
export ANSIBLE_HOME="$XDG_DATA_HOME/ansible"

### MySQL
if [[ -d "/opt/homebrew/opt/mysql-client/bin" ]]; then
  export PATH="/opt/homebrew/opt/mysql-client/bin:$PATH"
  export LDFLAGS="-L/opt/homebrew/opt/mysql-client/lib"
  export CPPFLAGS="-I/opt/homebrew/opt/mysql-client/include"
fi

### Starship
export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship/starship.toml"

### GCP
# - https://cloud.google.com/iap/docs/using-tcp-forwarding?hl=ja#increasing_the_tcp_upload_bandwidth
export CLOUDSDK_PYTHON_SITEPACKAGES=1

### opencode
export PATH="$HOME/.opencode/bin:$PATH"
