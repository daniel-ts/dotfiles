[ -n "${PROFILE_DEBUG}" ] && echo "running $ZDOTDIR/keybindings.zsh"

autoload edit-command-line; zle -N edit-command-line
bindkey "^x^e" edit-command-line
bindkey "^xd" fzf-cd-widget
bindkey "^x^f" fzf-file-widget
