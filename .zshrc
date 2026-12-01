# Which plugins would you like to load?
# Standard plugins can be found in ~/.oh-my-zsh/plugins/*
# Custom plugins may be added to ~/.oh-my-zsh/custom/plugins/
plugins+=(colored-man-pages fzf)
if [[ $TERM_PROGRAM != WarpTerminal ]]; then
  plugins+=(zsh-autosuggestions pip)
fi
plugins+=(zsh-syntax-highlighting)

. "$HOME/config.zsh"
