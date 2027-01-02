#!/bin/bash
# The desktop, and what its commands call, on top of system.sh. Every image has it.
source /ctx/common.sh

# Hyprland, the session and the shell (reynard-pkgs' wm-hyprland set).
DESKTOP=(
  hyprland hyprutils hyprlang hyprcursor hyprgraphics hyprwire aquamarine hyprtoolkit
  hyprland-guiutils xdg-desktop-portal-hyprland hyprpicker hyprsunset uwsm quickshell
  gpu-screen-recorder wf-recorder collar perk roam cardwire qt6-qtdeclarative
  qt6-qtmultimedia qt6-qtsvg qt6-qtwayland qt6-qtimageformats qt6-qtshadertools moult
  moult-qt5 plasma-breeze-qt6 plasma-breeze-qt5 kf6-qqc2-desktop-style
  kf5-qqc2-desktop-style lure xdg-utils xdg-terminal-exec xdg-desktop-portal
  xdg-desktop-portal-gtk xdg-user-dirs adw-gtk3-theme jq openssl asdcontrol
)

# Login: greetd runs the greeter in Hyprland and the Plymouth theme uses
# the script plugin. Secret Service uses oo7 for password logins and GNOME
# Keyring for autologin. reynard-security-fido2 sets security keys up, and the
# accounts service keeps everyone's name and picture.
LOGIN=(
  greetd accountsservice plymouth-plugin-script oo7-daemon oo7-portal pam_oo7 gcr
  gnome-keyring pam-u2f pamu2fcfg fido2-tools
)

# Reynard's own programs (soft forks in this repository) and the editor.
REYNARD=(
  snare pelt burrow kit-background kit-launcher kit-status warren stash albino den rouse
  trail jill backstage kiln forage spoor tether reynard-cli mask reynard-nvim
)

# Default apps from reynard-pkgs, vendor repos and Fedora: imv shows images,
# mpv plays video and audio, Papers reads PDFs.
APPS=(
  ghostty foot kitty helium-drm imv mpv papers voxtype kde-partitionmanager
  breeze-icon-theme pulseaudio-utils
)

# What the desktop's commands call.
TOOLS=(
  grim slurp wtype pamixer ffmpegthumbnailer ImageMagick qrencode zbar tesseract yt-dlp
  fastfetch inxi plocate tldr tree-sitter-cli whois tmux lua luarocks ruby cmake fakeroot
  bluez-tools gvfs-mtp gvfs-nfs gvfs-smb bsdtar libheif-tools libxkbcommon-utils
  util-linux-script perl-JSON-PP vips vips-tools xrandr mariadb-connector-c libpq
  compat-lua herdr usage playwright-cli try ssh-tpm-agent pi-coding-agent
  python3-cairo python3-gobject pipewire-utils librsvg2-tools rocm-smi host-spawn
  poppler-utils acl libsecret gnupg2 libvterm
)

INPUT_METHODS=(
  fcitx5 fcitx5-chewing fcitx5-chinese-addons fcitx5-gtk fcitx5-hangul fcitx5-mozc
  fcitx5-qt fcitx5-qt6 fcitx5-table-extra
)

FONTS=(
  jetbrainsmono-nerd-fonts google-noto-sans-mono-fonts terminus-fonts
  fontawesome-fonts-all
)

install_rpms "${DESKTOP[@]}" "${LOGIN[@]}" "${REYNARD[@]}" "${APPS[@]}" \
  "${TOOLS[@]}" "${INPUT_METHODS[@]}" "${FONTS[@]}"
