set fish_greeting

if [ "$TERM_PROGRAM" != "WarpTerminal" ]
  set -U fish_key_bindings fish_vi_key_bindings
  set -U fish_bind_mode insert
  function fish_user_key_bindings
    set -g fish_key_bindings fish_vi_key_bindings
    fish_default_key_bindings -M insert
    fish_vi_key_bindings --no-erase insert
  end
end

if test -x /opt/homebrew/bin/brew
  eval (/opt/homebrew/bin/brew shellenv)
end

if test "$TERM" = linux
  set -gx NO_NERD_FONT 1
  set -gx STARSHIP_CONFIG ~/.config/starship-tty.toml
else if set -q NO_NERD_FONT; and test "$TERM" = tmux-256color
  set -gx TERM tmux
end

if status is-interactive
  if set -q NO_NERD_FONT
    alias ff='fastfetch -c ~/.config/fastfetch/clean.jsonc'
  else if test "$TERM" = kmscon
    alias ff='fastfetch --logo-type chafa'
  else
    alias ff=fastfetch
  end
  alias of=onefetch
  if type -q starship
    starship init fish | source
    starship completions fish | source
  end
  if test -d .git && type -q onefetch
    onefetch
  else if type -q fastfetch
    if set -q NO_NERD_FONT
      fastfetch -c ~/.config/fastfetch/clean.jsonc
    else if test "$TERM" = kmscon
      fastfetch --logo-type chafa
    else
      fastfetch
    end
  else if type -q pfetch
    # I disabled "packages"
    set -gx PF_INFO "ascii title os host kernel uptime memory shell editor wm de palette"
    pfetch
  end
end

set -gx LESS "-miRXF"

set -gx EDITOR vi
if type -q nvim
  set -gx EDITOR nvim
else if type -q vim
  set -gx EDITOR vim
end

if type -q neovide
  set -gx VISUAL neovide
else
  set -gx VISUAL $EDITOR
end
alias v=$EDITOR
alias vi=$EDITOR
alias vim=$EDITOR

if type -q eza
  if set -q NO_NERD_FONT
    alias ll='eza -al --group-directories-first --sort extension'
  else
    alias ll='eza -al --icons --group-directories-first --sort extension'
  end
else if type -q ls-go
  alias ll='ls-go -alLkn'
else
  if test (uname -s) = Linux
    alias ll='command ls -FlAhp --color=auto'
  else
    alias ll='command ls -FGlAhp'
  end
end

function cd
  builtin cd $argv && ll
end

function mkcd
  mkdir -p "$argv[1]" && cd "$argv[1]"
end

function root
  builtin cd (git root)
  if test -d .git && command -v onefetch >/dev/null
    onefetch
  end
  ll
end

function ya
  set tmp (mktemp -t "yazi-cwd.XXXXXX")
  yazi $argv --cwd-file="$tmp"
  if set cwd (cat -- "$tmp"); and [ -n "$cwd" ]; and [ "$cwd" != "$PWD" ]
    cd "$cwd"
  end
  rm -f -- "$tmp"
end

function extract
  if test -f "$argv[1]"
    set fish_trace 1
    switch "$argv[1]"
      case '*.tar.xz'
        tar xfJ "$argv[1]"
      case '*.tar.bz2'
        tar xjf "$argv[1]"
      case '*.tar.gz'
        tar xzf "$argv[1]"
      case '*.bz2'
        bunzip2 "$argv[1]"
      case '*.rar'
        unrar e "$argv[1]"
      case '*.gz'
        gunzip "$argv[1]"
      case '*.tar'
        tar xf "$argv[1]"
      case '*.tbz2'
        tar xjf "$argv[1]"
      case '*.tgz'
        tar xzf "$argv[1]"
      case '*.zip'
        unzip "$argv[1]"
      case '*.Z'
        uncompress "$argv[1]"
      case '*.7z'
        7z x "$argv[1]"
      case '*'
        echo "'$argv[1]' cannot be extracted via extract()"
    end
  else
    echo "'$argv[1]' is not a valid file"
  end
end

if test -d ~/.local/bin
  fish_add_path ~/.local/bin
end
if test -d ~/go/bin
  fish_add_path ~/go/bin
end
if test -d ~/.cargo/bin
  fish_add_path ~/.cargo/bin
end
if test -d ~/.volta
  set -gx VOLTA_HOME "$HOME/.volta"
  fish_add_path "$VOLTA_HOME/bin"
end

alias py3=python3
alias ipy3='python3 -m IPython --no-confirm-exit'

alias gits="git s"
alias gitd="git d"
alias grep='grep --exclude-dir=node_modules --color=auto'
alias cp='cp -iv'
alias mv='mv -iv'
alias desk='cd ~/Desktop'
alias vidu='vi (git du)'
if type -q batcat
  alias bat=batcat
end

if type -q zoxide
  zoxide init fish | source
end

if command -v fzf >/dev/null
  fzf --fish | source
end
