#!/bin/bash
# Installs the Reynard desktop from the repository's reynard/ folder
# (/ctx/src/reynard) into the image: the desktop itself under
# /usr/share/reynard, Reynard's vendor files under /usr, and only what software
# reads from a fixed path into /etc (docs/porting/configuration.md). Nothing
# goes into /etc/skel.
set -ouex pipefail
source /ctx/date.sh

SRC=/ctx/src/reynard
DEST=/usr/share/reynard

# The desktop: commands, defaults, the shell, themes, icons, the example user
# configs, launchers, the manual Trail shows and the artwork the commands read.
install -d "$DEST"
cp -a "$SRC"/{bin,default,shell,themes,icons,config,applications,manual} "$DEST/"
install -m644 "$SRC"/{version,logo.txt,logo.svg,icon.txt,reynard-logo.svg,reynard-lockup.svg} "$DEST/"
install -Dm644 -t /usr/share/licenses/reynard "$SRC"/../{LICENSE,NOTICE}
# Qt draws compiled shaders only.
shader="$DEST/shell/Ui/shaders/match-icon.frag"
/usr/lib64/qt6/bin/qsb --glsl "300 es,330" -o "$shader.qsb" "$shader"
# The /usr/bin/reynard router stub ships in system_files (the overlay copy
# in the Containerfile places it there, after this script runs): it starts
# the router in its installed bin directory so it can discover its commands,
# and also supports symlinks that deliberately select another directory.
# The commit and the packages: what is made from either is made again when this
# changes (themes, zsh's completions).
printf '%s %s\n' "${SOURCE_SHA:-unknown}" "$(rpm -qa | sort | sha256sum | cut -c1-16)" >"$DEST/build-id"

# Copies every file under a source folder into a destination folder, keeping
# the layout and modes.
place() {
  local from=$1 to=$2
  [[ -d $from ]] || return 0
  install -d "$to"
  cp -a "$from/." "$to/"
}

# Vendor paths under /usr, where an administrator can still override in /etc.
place "$SRC/etc/sysctl.d" /usr/lib/sysctl.d
place "$SRC/etc/tmpfiles.d" /usr/lib/tmpfiles.d
place "$SRC/etc/udev/rules.d" /usr/lib/udev/rules.d
place "$SRC/etc/sysusers.d" /usr/lib/sysusers.d
for dir in "$SRC"/etc/systemd/*.conf.d; do
  place "$dir" "/usr/lib/systemd/${dir##*/}"
done
place "$SRC/etc/systemd/user" /usr/lib/systemd/user
place "$SRC/etc/NetworkManager/conf.d" /usr/lib/NetworkManager/conf.d
place "$SRC/etc/NetworkManager/dispatcher.d" /usr/lib/NetworkManager/dispatcher.d
place "$SRC/etc/pipewire" /usr/share/pipewire

# Install vendor units under /usr/lib/systemd/system, keeping full overrides of
# packaged units (which drop-ins cannot clear After= on) under /etc/systemd/system.
tar -C "$SRC/etc/systemd/system" \
  --exclude='./plymouth-*.service' \
  --exclude='./systemd-user-sessions.service' -cf - . |
  tar -C /usr/lib/systemd/system --no-overwrite-dir -xf -
install -Dm644 "$SRC/etc/systemd/system/systemd-user-sessions.service" \
  /etc/systemd/system/systemd-user-sessions.service
for unit in "$SRC"/etc/systemd/system/plymouth-*.service; do
  install -Dm644 "$unit" "/etc/systemd/system/${unit##*/}"
done

# Fixed /etc paths.
install -Dm644 "$SRC/etc/profile.d/reynard.sh" /etc/profile.d/reynard.sh
# New terminals skip the profile.d scripts whose work the session has already done.
for rc in /etc/bashrc /etc/zshrc; do
  sed -i 's|^\( *\)for i in /etc/profile\.d/\*\.sh; do$|&\n\1    . /usr/share/reynard/default/shell/profile-skip \&\& continue|' "$rc"
  grep -Fq 'default/shell/profile-skip && continue' "$rc"
done
cat >>/etc/zshrc <<'EOF'

# Reynard's setup, for interactive zsh.
if [[ -o interactive ]]; then
  source /usr/share/reynard/default/shell/common/env-bootstrap
  source "$REYNARD_PATH/default/zsh/rc"
fi
EOF
# Keep Fedora's sshd PAM stack and add the environment rule at the end.
[[ -f /etc/pam.d/sshd ]]
ssh_pam_env="session    optional     pam_env.so conffile=/etc/security/reynard-ssh-env.conf readenv=0"
if ! grep -Fxq "$ssh_pam_env" /etc/pam.d/sshd; then
  printf '\n%s\n' "$ssh_pam_env" >>/etc/pam.d/sshd
fi
# sudo and the desktop's prompts read what may stand in for the password from a
# file of our own (/usr/lib/pam.d/reynard-*), so setting that up never changes
# Fedora's, and their updates keep coming.
for login in /etc/pam.d/sudo:reynard-sudo /usr/lib/pam.d/polkit-1:reynard-polkit; do
  file=${login%:*} ours=${login#*:}
  for kind in auth account; do
    grep -Eq "^${kind}[[:space:]]" "$file"
    sed -i "0,/^${kind}[[:space:]]/s//$kind       include      $ours\n&/" "$file"
  done
done
install -d /etc/pam.d /etc/security /etc/sudoers.d /etc/mise/conf.d /etc/xdg/kitty /etc/xkb
install -m440 "$SRC"/etc/sudoers.d/* /etc/sudoers.d/
install -m644 "$SRC"/etc/mise/conf.d/* /etc/mise/conf.d/
install -m644 "$SRC/etc/xdg/kitty/kitty.conf" /etc/xdg/kitty/kitty.conf
install -Dm644 "$SRC/config/foot/foot.ini" /etc/xdg/foot/foot.ini
install -Dm644 "$SRC/config/tmux/tmux.conf" /etc/tmux.conf
git config --system include.path /usr/share/reynard/config/git/config
install -Dm644 "$SRC/config/lazygit/config.yml" /etc/xdg/lazygit/config.yml
install -Dm644 "$SRC/config/hypr/hyprsunset.conf" /etc/xdg/hypr/hyprsunset.conf
install -Dm644 "$SRC/config/qtengine/config.json" /etc/xdg/qtengine/config.json
place "$SRC/config/fcitx5" /etc/xdg/fcitx5
place "$SRC/config/wireplumber/wireplumber.conf.d" /usr/share/wireplumber/wireplumber.conf.d
place "$SRC/etc/dconf/db/local.d" /etc/dconf/db/local.d
dconf update
# The image uses the user unit for Fcitx and keeps the printer applet quiet.
install -Dm644 -t /etc/xdg/autostart "$SRC/config/autostart/"{org.fcitx.Fcitx5,print-applet}.desktop
cp -a "$SRC/etc/xkb/." /etc/xkb/
install -Dm644 "$SRC/etc/fastfetch/config.jsonc" /etc/fastfetch/config.jsonc
install -m644 "$SRC/etc/uresourced.conf" /etc/uresourced.conf
install -Dm644 "$SRC/etc/gnupg/dirmngr.conf" /etc/gnupg/dirmngr.conf
# Fedora lets administrators manage printers without a password, and so any program
# they run. Leaving wheel out has Settings and the printer app ask for it. Fails
# when Fedora's line moves, as it then needs a look.
grep -qx 'SystemGroup sys root wheel' /etc/cups/cups-files.conf
sed -i 's/^SystemGroup .*/SystemGroup cups-browsed sys root/' /etc/cups/cups-files.conf
install -m644 "$SRC/etc/cups/cups-browsed.conf" /etc/cups/cups-browsed.conf
for rule in "$SRC"/etc/sudoers.d/*; do
  visudo -c -q -f "/etc/sudoers.d/${rule##*/}"
done

# Voxtype's Reynard-managed config: the tuned system-wide default (no
# per-transcription notifications, max duration 300s).
install -Dm644 "$SRC/default/voxtype/config.toml" /etc/voxtype/config.toml

# The desktop's own vendor files.
install -Dm644 -t /usr/share/polkit-1/actions "$SRC"/default/polkit/*.policy
install -Dm644 -t /usr/share/polkit-1/rules.d "$SRC"/default/polkit/*.rules
install -Dm644 -t /usr/lib/environment.d "$SRC"/default/environment.d/*.conf
install -Dm644 "$SRC/default/fontconfig/conf.avail/50-reynard.conf" /usr/share/fontconfig/conf.avail/50-reynard.conf
ln -sf /usr/share/fontconfig/conf.avail/50-reynard.conf /etc/fonts/conf.d/50-reynard.conf
install -Dm644 -t /usr/share/xdg-terminal-exec "$SRC"/default/xdg-terminal-exec/*.list
install -Dm644 "$SRC/default/applications/mimeapps.list" /usr/share/applications/mimeapps.list
install -Dm644 -t /usr/share/fonts/reynard "$SRC/default/fonts/reynard/reynard.ttf"
# This font is copied after package transactions, so their fontconfig cache hooks
# could not see it. Refresh the parent cache so Qt and Fontconfig resolve family
# "reynard" and its supplementary private-use glyphs in the built image.
fc-cache -f /usr/share/fonts
install -Dm644 -t /usr/share/plymouth/themes/reynard "$SRC"/default/plymouth/*
install -Dm644 -t /usr/share/wayland-sessions "$SRC/default/wayland-sessions/reynard.desktop"
install -Dm644 -t /usr/share/uwsm/env.d "$SRC/default/uwsm/env.d/10-reynard"
place "$SRC/default/systemd/user" /usr/lib/systemd/user
# systemd runs sleep hooks from /usr/lib only, never from /etc.
install -Dm755 -t /usr/lib/systemd/system-sleep "$SRC"/default/systemd/system-sleep/{reynard-sleep-stats,fprintd-resume,unmount-fuse}
install -Dm644 -t /usr/lib/systemd/system/fprintd.service.d "$SRC/default/systemd/system/fprintd.service.d/10-stop-timeout.conf"

# The browser extensions, packed, and the policies that install them.
"$(dirname "$0")/browser-extensions/pack.py" "$SRC"

# Reynard's launchers and their icons.
install -Dm644 -t /usr/share/applications "$SRC"/applications/*.desktop
for icon in "$SRC"/applications/icons/*.png; do
  install -Dm644 "$icon" "/usr/share/icons/hicolor/256x256/apps/${icon##*/}"
done
install -Dm644 "$SRC/default/plymouth/logo.png" /usr/share/pixmaps/reynard.png

# Which catalog software this image's RPMs already satisfy, for
# reynard-software's installed-(image) status. Packages are installed by now.
bash "$(dirname "$0")/generate-image-software.sh"

# Dictation's Medium model, so it works before anything is downloaded. Its credit
# is in the manual's dictation chapter.
medium=$(jq -c .medium "$SRC/default/voxtype/tiers.json")
medium_file=/usr/share/voxtype/models/$(jq -r .file <<<"$medium")
mkdir -p "${medium_file%/*}"
curl -fsSL --retry 3 --proto =https --proto-redir =https -o "$medium_file" "$(jq -r .url <<<"$medium")"
echo "$(jq -r .sha256 <<<"$medium")  $medium_file" | sha256sum -c -
