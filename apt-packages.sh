#!/bin/bash

sudo apt-get update -y

sudo apt-get install -y software-properties-common
sudo add-apt-repository ppa:aos1/diff-so-fancy
sudo add-apt-repository ppa:zhangsongcui3371/fastfetch
sudo apt-get update -y
sudo apt-get install --ignore-missing -y git libsecret-1-0 libsecret-1-dev ripgrep zoxide tldr curl xclip shellcheck fastfetch bat fd-find fzf fish jq diff-so-fancy build-essential ffmpeg unzip pipx

if [ -d /usr/share/doc/git/contrib/credential/libsecret ] && [ ! -x /usr/lib/git-core/git-credential-libsecret ]; then
  sudo make -C /usr/share/doc/git/contrib/credential/libsecret
  sudo ln -fs /usr/share/doc/git/contrib/credential/libsecret/git-credential-libsecret /usr/lib/git-core/git-credential-libsecret
fi

curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
  && sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
  && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
  && sudo apt update \
  && sudo apt install -y gh

sudo mkdir -p /etc/apt/keyrings
wget -qO- https://raw.githubusercontent.com/eza-community/eza/main/deb.asc | sudo gpg --dearmor -o /etc/apt/keyrings/gierens.gpg
echo "deb [signed-by=/etc/apt/keyrings/gierens.gpg] http://deb.gierens.de stable main" | sudo tee /etc/apt/sources.list.d/gierens.list
sudo chmod 644 /etc/apt/keyrings/gierens.gpg /etc/apt/sources.list.d/gierens.list
sudo apt update
sudo apt install -y eza

chsh -s /usr/bin/fish

sudo snap install onefetch
sudo snap install --classic nvim

# install starship
if ! command -v starship >/dev/null; then
  curl -sS https://starship.rs/install.sh | sh -s -- --yes
fi

~/.cargo/bin/cargo install --locked yazi-fm yazi-cli git-delta

# install nerd font
while true; do
  read -rp "Do you want to install nerd fonts? (Y/n): " yn
  case $yn in
    [Yy]* ) INSTALL_FONTS=1; break;;
    [Nn]* ) INSTALL_FONTS=0; break;;
    '' ) INSTALL_FONTS=1; break;;
    * ) echo "Please answer y or n";;
  esac
done

if [ "$INSTALL_FONTS" -eq 1 ]; then
  git clone --depth 1 https://github.com/ryanoasis/nerd-fonts "$HOME/Downloads/fonts"
  pushd ~/Downloads/fonts
  ./install.sh Inconsolata
  popd
fi
