# ~/.zshrc

# History configuration
HISTSIZE=100000
SAVEHIST=1000000
HISTFILE=$XDG_DATA_HOME/zsh/history

# Create history file directory if it doesn't exist
[[ -d $XDG_DATA_HOME/zsh ]] || mkdir -p $XDG_DATA_HOME/zsh

# Enable command auto-correction
setopt correct

# Various zsh options
setopt auto_cd
setopt auto_pushd
setopt pushd_ignore_dups
setopt share_history
setopt hist_ignore_all_dups
setopt hist_ignore_space

# Enable command completion
# 補完関数の追加は compinit より前に fpath へ入れる必要がある
# （Docker Desktop は .zshrc 末尾に追記してくるが、そこでは間に合わないため手動でここへ移動）
[[ -d $HOME/.docker/completions ]] && fpath=($HOME/.docker/completions $fpath)
typeset -U fpath

autoload -Uz compinit
[[ -d $XDG_CACHE_HOME/zsh ]] || mkdir -p $XDG_CACHE_HOME/zsh
_zcompdump=$XDG_CACHE_HOME/zsh/zcompdump
# [[ ]] 内の (#q...) は extended_glob が無いと常に真になるため、配列代入で glob する。
_zcompdump_stale=($_zcompdump(N.mh+24))
if (( $#_zcompdump_stale )); then
  compinit -d $_zcompdump
  touch $_zcompdump # 内容に変化が無いと更新されず、以降毎回ここを通るため
else
  compinit -C -d $_zcompdump
fi
unset _zcompdump _zcompdump_stale

# Key bindings
bindkey "^[[1;3D" backward-word # Option + ←
bindkey "^[[1;3C" forward-word  # Option + →

##### plugins #####
eval "$(sheldon source)"

##### totsuka #####
# sheldon の custom plugins は defer 読み込みなので、そちらには置けない。
# herdr が prompt 直後に打ち込む起動コマンドは deferred source より先に走りうる
# （実測: 起動直後に打ったコマンドからは、defer で読む変数がまだ見えない）。
# hishtory のフック解除も `eval "$(sheldon source)"` の後である必要がある。
source $ZDOTDIR/plugins/totsuka.zsh
