#!/bin/bash

set -e

DIR=$(dirname $(dirname $(readlink -f $0)))

$DIR/install-dotfiles.sh

[ -L ~/.config/hypr ] && rm ~/.config/hypr
ln -s "$DIR/hypr" ~/.config/hypr
[ -L ~/.config/waybar ] && rm ~/.config/waybar
ln -s "$DIR/waybar" ~/.config/waybar
[ -L ~/.config/wofi ] && rm ~/.config/wofi
ln -s "$DIR/wofi" ~/.config/wofi
[ -L ~/.config/swaync ] && rm ~/.config/swaync
ln -s "$DIR/swaync" ~/.config/swaync
[ -L ~/.config/swayosd ] && rm ~/.config/swayosd
ln -s "$DIR/swayosd" ~/.config/swayosd
[ -L ~/.config/fastfetch ] && rm ~/.config/fastfetch
ln -s "$DIR/fastfetch" ~/.config/fastfetch
[ -L ~/.config/xdg-desktop-portal ] && rm ~/.config/xdg-desktop-portal
ln -s "$DIR/xdg-desktop-portal" ~/.config/xdg-desktop-portal
[ -L ~/.config/gtk-3.0 ] && rm ~/.config/gtk-3.0
ln -s "$DIR/gtk" ~/.config/gtk-3.0
[ -L ~/.config/gtk-4.0 ] && rm ~/.config/gtk-4.0
ln -s "$DIR/gtk" ~/.config/gtk-4.0
[ -L ~/.config/qt5ct ] && rm ~/.config/qt5ct
ln -s "$DIR/qt" ~/.config/qt5ct
[ -L ~/.config/qt6ct ] && rm ~/.config/qt6ct
ln -s "$DIR/qt" ~/.config/qt6ct
[ -L ~/.config/quickshell ] && rm ~/.config/quickshell
ln -s "$DIR/quickshell" ~/.config/quickshell
[ -L ~/.config/wireplumber ] && rm ~/.config/wireplumber
ln -s "$DIR/wireplumber" ~/.config/wireplumber

mkdir -p ~/.local/share/applications
ln -fs "$DIR/applications/nvim.desktop" ~/.local/share/applications/nvim.desktop
ln -fs "$DIR/applications/hypr-cheatsheet.desktop" ~/.local/share/applications/hypr-cheatsheet.desktop
ln -fs "$DIR/applications/extract-zip.desktop" ~/.local/share/applications/extract-zip.desktop

sudo ln -fs "$DIR/arch/pacman.conf" /etc/pacman.conf

sudo pacman -Syu kitty ghostty fish neovim man-pages man-db hyprland hyprpm hyprpaper hypridle hyprlock hyprsunset hyprcursor hyprpolkitagent waybar egl-wayland wl-clipboard \
  xdg-desktop-portal xdg-desktop-portal-hyprland xdg-desktop-portal-gtk tmux thunar thunar-volman ffmpegthumbnailer tumbler firefox htop powertop brightnessctl wofi \
  eza ripgrep fd fzf zoxide tldr bat onefetch jq jless starship rustup git-delta ttf-inconsolata ttf-inconsolata-nerd yazi ristretto mpv vlc vlc-plugin-ffmpeg less unzip \
  fastfetch greetd gnome-themes-extra swaync swayosd gvfs grim slurp blueman wiremix resvg socat network-manager-applet inetutils python-pipx wf-recorder spotify-launcher \
  noto-fonts-emoji adobe-source-han-sans-cn-fonts fcitx5 fcitx5-configtool fcitx5-chinese-addons keyd quickshell cava qt5ct qt6ct gnome-keyring libsecret v4l-utils \
  cups cups-filters avahi system-config-printer ghostscript evince kmscon chafa pacman-contrib net-tools snapshot

systemctl --user enable --now gnome-keyring-daemon.socket

# Auto-unlock gnome-keyring at login via greetd PAM
if ! grep -q "pam_gnome_keyring.so" /etc/pam.d/greetd; then
  sudo sh -c 'printf "\nauth       optional     pam_gnome_keyring.so\nsession    optional     pam_gnome_keyring.so auto_start\n" >> /etc/pam.d/greetd'
fi

sudo mkdir -p /etc/keyd
sudo ln -fs "$DIR/keyd/default.conf" /etc/keyd/default.conf
sudo systemctl enable --now keyd

sudo mkdir -p /etc/kmscon
sudo ln -fs "$DIR/kmscon/kmscon.conf" /etc/kmscon/kmscon.conf
sudo ln -fs /usr/lib/systemd/system/kmsconvt@.service /etc/systemd/system/getty.target.wants/kmsconvt@tty2.service

chsh -s /bin/fish
starship preset plain-text-symbols -o ~/.config/starship-tty.toml --force
xdg-mime default nvim.desktop text/plain
xdg-mime default thunar.desktop inode/directory
xdg-mime default extract-zip.desktop application/zip
xdg-mime default org.xfce.ristretto.desktop image/png image/gif image/jpeg image/bmp image/tiff image/svg+xml image/webp

rustup default stable
cargo install --locked mdcat rusty-rain
# rusty-rain -s -g classic
cargo build --release --manifest-path "$DIR/quickshell/hud/telemetry/Cargo.toml"

# Unfortunate hack that is necessary for opening `.desktop` files where `Terminal=true`.
sudo ln -fs /usr/bin/ghostty /usr/bin/gnome-terminal

mkdir -p ~/.config/fcitx5/
ln -fs "$DIR/fcitx5.profile" ~/.config/fcitx5/profile
ln -fs "$DIR/chrome-flags.conf" ~/.config/chrome-flags.conf

mkdir -p ~/Desktop ~/Documents ~/Downloads ~/Pictures ~/Videos
ln -fs "$DIR/user-dirs.dirs" ~/.config/user-dirs.dirs

sudo cp "$DIR/grub/space.jpg" /boot/grub
sudo grub-mkfont -s 32 -o /boot/grub/fonts/Inconsolata32.pf2 /usr/share/fonts/TTF/Inconsolata-Regular.ttf
sudo sh -c 'echo GRUB_BACKGROUND="/boot/grub/space.jpg" >> /etc/default/grub'
sudo sh -c 'echo GRUB_FONT="/boot/grub/fonts/Inconsolata32.pf2" >> /etc/default/grub'

if [ ! -f /swapfile ]; then
  read -rp "Create a swapfile? [y/N] " create_swap
  if [[ "$create_swap" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    ram_gb=$(awk '/MemTotal:/ {printf "%d", ($2 + 1048575) / 1048576}' /proc/meminfo)
    read -rp "Swapfile size in GB (at least ${ram_gb}G needed to enable hibernation): " swap_gb
    if [[ "$swap_gb" =~ ^[1-9][0-9]*$ ]]; then
      sudo mkswap -U clear --size "${swap_gb}G" --file /swapfile
      sudo swapon /swapfile
      if ! grep -q '^/swapfile ' /etc/fstab; then
        echo '/swapfile none swap defaults 0 0' | sudo tee -a /etc/fstab >/dev/null
      fi
      if (( swap_gb >= ram_gb )); then
        read -rp "Configure GRUB resume parameters for hibernation? [y/N] " enable_resume
        if [[ "$enable_resume" =~ ^[Yy]([Ee][Ss])?$ ]]; then
          root_uuid=$(findmnt -no UUID -T /swapfile)
          resume_offset=$(sudo filefrag -v /swapfile | awk '$1=="0:" {print substr($4, 1, length($4)-2)}')
          if ! grep -q 'resume=' /etc/default/grub; then
            sudo sed -i "s/^GRUB_CMDLINE_LINUX_DEFAULT=\"\(.*\)\"/GRUB_CMDLINE_LINUX_DEFAULT=\"\1 resume=UUID=${root_uuid} resume_offset=${resume_offset}\"/" /etc/default/grub
          fi
        fi
      fi
    else
      echo "Invalid swapfile size '$swap_gb'; skipping swapfile creation."
    fi
  fi
fi

sudo grub-mkconfig -o /boot/grub/grub.cfg

if grep -q 'resume=' /etc/default/grub; then
  sudo install -Dm644 "$DIR/systemd/sleep.conf.d/10-suspend-then-hibernate.conf" /etc/systemd/sleep.conf.d/10-suspend-then-hibernate.conf
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
    sudo install -Dm644 "$DIR/systemd/logind.conf.d/10-lid.conf" /etc/systemd/logind.conf.d/10-lid.conf
  fi
fi

sudo install -Dm644 "$DIR/systemd/logind.conf.d/20-kill-user-processes.conf" /etc/systemd/logind.conf.d/20-kill-user-processes.conf

if [ -d /sys/module/hid_asus ]; then
  sudo install -Dm755 "$DIR/systemd/system-sleep/hid-asus-reload" /usr/lib/systemd/system-sleep/hid-asus-reload
fi

if [ -d /sys/class/backlight/intel_backlight ] &&
   strings /sys/class/backlight/intel_backlight/device/edid 2>/dev/null | grep -q '^ATNA' &&
   ! grep -q 'i915.enable_dpcd_backlight=1' /etc/default/grub; then
  echo "NOTE: Samsung OLED panel detected on intel_backlight. Add 'i915.enable_dpcd_backlight=1' to GRUB_CMDLINE_LINUX_DEFAULT in /etc/default/grub and re-run grub-mkconfig."
fi

if pacman -Qq nvidia-utils >/dev/null 2>&1; then
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null; then
    sudo cp -f "$DIR/nvidia/nvidia-pm.conf" /etc/modprobe.d/nvidia-pm.conf
    sudo cp -f "$DIR/nvidia/80-nvidia-pm.rules" /etc/udev/rules.d/80-nvidia-pm.rules
    sudo systemctl enable nvidia-suspend.service nvidia-resume.service
    sudo mkinitcpio -P
  fi
  if grep -q 'resume=' /etc/default/grub; then
    sudo systemctl enable nvidia-hibernate.service nvidia-resume.service
  fi
fi

sudo systemctl enable --now blueman-mechanism.service bluetooth swayosd-libinput-backend.service cups avahi-daemon
if ! sudo grep -q '^ErrorPolicy ' /etc/cups/cupsd.conf; then
  echo 'ErrorPolicy retry-job' | sudo tee -a /etc/cups/cupsd.conf >/dev/null
  sudo systemctl restart cups.service
fi

if [ -d /sys/module/asus_nb_wmi ]; then
  sudo pacman -S --needed asusctl rog-control-center
  sudo systemctl disable --now power-profiles-daemon.service 2>/dev/null || true
  sudo systemctl start asusd.service
else
  sudo pacman -S --needed power-profiles-daemon
  sudo systemctl enable --now power-profiles-daemon.service
fi
if pacman -Qq thermald >/dev/null 2>&1; then
  sudo systemctl enable --now thermald.service
fi

# I prefer to have systemd-resolved, rather than NetworkManager, handle hostnames since it supports mDNS out of the box.
sudo systemctl enable --now systemd-resolved
sudo ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
sudo sh -c 'echo MulticastDNS=yes >> /etc/systemd/resolved.conf'
sudo sh -c 'echo LLMNR=no >> /etc/systemd/resolved.conf'
sudo sh -c 'echo DNSStubListener=yes >> /etc/systemd/resolved.conf'
sudo systemctl restart systemd-resolved

# Automatically update timezone when a network connection comes up
sudo install -Dm755 "$DIR/NetworkManager/dispatcher.d/no-wait.d/09-timezone" /etc/NetworkManager/dispatcher.d/no-wait.d/09-timezone
sudo ln -sf /etc/NetworkManager/dispatcher.d/no-wait.d/09-timezone /etc/NetworkManager/dispatcher.d/09-timezone
sudo systemctl enable --now NetworkManager-dispatcher.service

hyprpm update
hyprpm add https://github.com/gfhdhytghd/hymission
hyprpm enable hymission
hyprpm reload

mkdir -p ~/src
cd ~/src
git clone https://aur.archlinux.org/yay.git
cd yay
makepkg -si
yay -S bibata-cursor-theme-bin sysc-greet-hyprland adwaita-colors-icon-theme pipes-rs lavat-git csakura 1password google-chrome
# lavat -g -c ff5ea0 -k bd5eff
# pipes-rs -p 8 -c ansi

xdg-settings set default-web-browser google-chrome.desktop

sudo mkdir -p /usr/share/sysc-greet/themes
sudo cp -f "$DIR/sysc-greet/themes/cyberdream.toml" /usr/share/sysc-greet/themes/cyberdream.toml
sudo cp -f "$DIR/sysc-greet/hyprland-greeter-mirror.lua" /etc/greetd/hyprland-greeter-mirror.lua
sudo sed -i 's|/etc/greetd/hyprland-greeter-config\.lua|/etc/greetd/hyprland-greeter-mirror.lua|g' /etc/greetd/config.toml
sudo install -d -o greeter -g greeter /var/lib/greeter/.config/xdg-desktop-portal
sudo install -Dm644 -o greeter -g greeter "$DIR/sysc-greet/portals.conf" /var/lib/greeter/.config/xdg-desktop-portal/portals.conf

gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'
gsettings set org.gnome.desktop.interface icon-theme 'Adwaita-pink'

ir_cam=""
for dev in /dev/v4l/by-path/*-video-index0; do
  [ -e "$dev" ] || continue
  if v4l2-ctl --device="$dev" --list-formats 2>/dev/null | grep -q "'GREY'"; then
    ir_cam="$dev"
    break
  fi
done

if [ -n "$ir_cam" ]; then
  yay -S --needed howdy-next
  if [ -z "$(ls -A /usr/share/howdy/models 2>/dev/null)" ]; then
    sudo howdy download-models
  fi
  sudo howdy set device_path "$ir_cam"
  sudo howdy set dark_threshold 95
  sudo cp -f "$DIR/pam.d/hyprlock" /etc/pam.d/hyprlock
  sudo cp -f "$DIR/pam.d/polkit-1" /etc/pam.d/polkit-1
  sudo systemctl daemon-reload

  read -rp "Enroll your face with Howdy now? [y/N] " enroll_face
  if [[ "$enroll_face" =~ ^[Yy]([Ee][Ss])?$ ]]; then
    sudo howdy add
  fi
fi
