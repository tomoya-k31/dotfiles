# $ZDOTDIR/.zshenv
# ZDOTDIR を引き継いだ子シェルは ~/.zshenv を読まないため、足りない PATH だけを末尾に補う。
# 直接 source すると親の venv や LC_ALL 等を上書きするので、サブシェルで PATH だけ取り出す。
# ~/.zshenv と同様に無効化する（/etc/zprofile の path_helper が PATH の順序を変えるため）。
unsetopt GLOBAL_RCS
typeset -U path
path+=(${(s.:.)"$(source "$HOME/.zshenv" >/dev/null; print -r -- "$PATH")"})
