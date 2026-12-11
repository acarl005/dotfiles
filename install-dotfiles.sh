#!/bin/bash

set -e

DIR="$(dirname "$(readlink -f $0)")"

mkdir -p ~/.config/{powershell,fish}

rm -rf ~/.config/nvim
ln -i -s "$DIR/nvim" ~/.config/nvim

[ -L ~/.config/kitty ] && rm ~/.config/kitty
ln -s "$DIR/kitty" ~/.config/kitty
[ -L ~/.config/ghostty ] && rm ~/.config/ghostty
ln -s "$DIR/ghostty" ~/.config/ghostty

ln -fs "$DIR/.ripgreprc" ~/.ripgreprc
ln -fs "$DIR/common-config.sh" ~/common-config.sh
ln -fs "$DIR/config.zsh" ~/config.zsh
ln -fs "$DIR/fish/config.fish" ~/.config/fish/config.fish
[ -L ~/.config/fish/completions ] && rm ~/.config/fish/completions
ln -s "$DIR/fish/completions" ~/.config/fish/completions
ln -fs "$DIR/Microsoft.PowerShell_profile.ps1" ~/.config/powershell
ln -fs "$DIR/.gitconfig" ~/.gitconfig
ln -fs "$DIR/.gitignore_global" ~/.gitignore_global
ln -fs "$DIR/.inputrc" ~/.inputrc
ln -fs "$DIR/.psqlrc" ~/.psqlrc
ln -fs "$DIR/.pythonrc.py" ~/.pythonrc.py
ln -fs "$DIR/starship.toml" ~/.config/starship.toml
ln -fs "$DIR/.bashrc" ~/.bashrc
ln -fs "$DIR/.tmux.conf" ~/.tmux.conf
command cp -f "$DIR/.zshrc" ~/.zshrc
command cp -f "$DIR/.bash_profile" ~/.bash_profile
