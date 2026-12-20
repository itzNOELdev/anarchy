#!/bin/bash
# Installs the Anarchy desktop from the repository's anarchy/ folder
# (/ctx/src/anarchy) into the image: the desktop itself under
# /usr/share/anarchy, Anarchy's vendor files under /usr, and only what software
# reads from a fixed path into /etc (docs/porting/configuration.md). Nothing
# goes into /etc/skel.
set -ouex pipefail

SRC=/ctx/src/anarchy
DEST=/usr/share/anarchy

# The desktop: commands, defaults, the shell, themes, icons, the example user
# configs, launchers and the artwork the commands read.
install -d "$DEST"
cp -a "$SRC"/{bin,default,shell,themes,icons,config,applications} "$DEST/"
install -m644 "$SRC"/{version,logo.txt,logo.svg,icon.txt,anarchy-logo.svg} "$DEST/"
# Start the router in its installed bin directory so it can discover its
# commands. The router also supports symlinks that deliberately select another
# command directory.
rm -f /usr/bin/anarchy
cat >/usr/bin/anarchy <<'ROUTER'
#!/bin/bash
# A checkout linked with `anarchy dev link` is the session's ANARCHY_PATH;
# interactive shells keep its bin directory off PATH, so this is the way in.
router="${ANARCHY_PATH:-/usr/share/anarchy}/bin/anarchy"
[[ -x $router ]] || router=/usr/share/anarchy/bin/anarchy
exec "$router" "$@"
ROUTER
chmod 0755 /usr/bin/anarchy
printf '%s %s\n' "${SOURCE_SHA:-unknown}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$DEST/build-id"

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
place "$SRC/etc/modprobe.d" /usr/lib/modprobe.d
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
install -Dm644 "$SRC/etc/profile.d/anarchy.sh" /etc/profile.d/anarchy.sh
# Keep Fedora's sshd PAM stack and add the environment rule at the end.
[[ -f /etc/pam.d/sshd ]]
ssh_pam_env="session    optional     pam_env.so conffile=/etc/security/anarchy-ssh-env.conf readenv=0"
if ! grep -Fxq "$ssh_pam_env" /etc/pam.d/sshd; then
  printf '\n%s\n' "$ssh_pam_env" >>/etc/pam.d/sshd
fi
install -d /etc/pam.d /etc/security /etc/sudoers.d /etc/mise/conf.d /etc/xdg/kitty /etc/xkb
install -m644 "$SRC/etc/security/faillock.conf" /etc/security/faillock.conf
install -m440 "$SRC"/etc/sudoers.d/* /etc/sudoers.d/
install -m644 "$SRC"/etc/mise/conf.d/* /etc/mise/conf.d/
install -m644 "$SRC/etc/xdg/kitty/kitty.conf" /etc/xdg/kitty/kitty.conf
install -Dm644 "$SRC/config/foot/foot.ini" /etc/xdg/foot/foot.ini
install -Dm644 "$SRC/config/tmux/tmux.conf" /etc/tmux.conf
git config --system --add include.path "$DEST/config/git/config"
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
install -Dm644 "$SRC/etc/gnupg/dirmngr.conf" /etc/gnupg/dirmngr.conf
# cupsd reads cups-files.conf as lp, which owns it in Fedora's package.
install -m640 -g lp "$SRC/etc/cups/cups-files.conf" /etc/cups/cups-files.conf
install -m644 "$SRC/etc/cups/cups-browsed.conf" /etc/cups/cups-browsed.conf
for rule in "$SRC"/etc/sudoers.d/*; do
  visudo -c -q -f "/etc/sudoers.d/${rule##*/}"
done

# The desktop's own vendor files.
install -Dm644 -t /usr/share/polkit-1/actions "$SRC"/default/polkit/*.policy
install -Dm644 -t /usr/lib/environment.d "$SRC"/default/environment.d/*.conf
install -Dm644 "$SRC/default/fontconfig/conf.avail/50-anarchy.conf" /usr/share/fontconfig/conf.avail/50-anarchy.conf
ln -sf /usr/share/fontconfig/conf.avail/50-anarchy.conf /etc/fonts/conf.d/50-anarchy.conf
install -Dm644 -t /usr/share/xdg-terminal-exec "$SRC"/default/xdg-terminal-exec/*.list
install -Dm644 "$SRC/default/applications/mimeapps.list" /usr/share/applications/mimeapps.list
install -Dm644 -t /usr/share/fonts/anarchy "$SRC/default/fonts/anarchy/anarchy.ttf"
# This font is copied after package transactions, so their fontconfig cache hooks
# could not see it. Refresh the parent cache so Qt and Fontconfig resolve family
# "anarchy" and its supplementary private-use glyphs in the built image.
fc-cache -f /usr/share/fonts
install -Dm644 -t /usr/share/plymouth/themes/anarchy "$SRC"/default/plymouth/*
install -Dm644 -t /usr/share/wayland-sessions "$SRC/default/wayland-sessions/anarchy.desktop"
install -Dm644 -t /usr/share/uwsm/env.d "$SRC/default/uwsm/env.d/10-anarchy"
place "$SRC/default/systemd/user" /usr/lib/systemd/user
# Vendor units must resolve their commands before a user session sets PATH.
find "$SRC/etc/systemd" "$SRC/default/systemd/user" -type f -print0 |
  while IFS= read -r -d '' unit; do
    case "$unit" in
      "$SRC/etc/systemd/"*) installed="/usr/lib/systemd/${unit#"$SRC/etc/systemd/"}" ;;
      *) installed="/usr/lib/systemd/user/${unit#"$SRC/default/systemd/user/"}" ;;
    esac
    if [[ -f $installed ]] && grep -q '/usr/bin/anarchy-' "$installed"; then
      sed -i 's|/usr/bin/anarchy-|/usr/share/anarchy/bin/anarchy-|g' "$installed"
    fi
  done
install -Dm755 -t /usr/lib/systemd/system-sleep "$SRC/default/systemd/system-sleep/anarchy-sleep-stats" "$SRC/default/systemd/system-sleep/unmount-fuse"

# Anarchy's launchers and their icons.
install -Dm644 -t /usr/share/applications "$SRC"/applications/*.desktop
for icon in "$SRC"/applications/icons/*.png; do
  install -Dm644 "$icon" "/usr/share/icons/hicolor/256x256/apps/${icon##*/}"
done
install -Dm644 "$SRC/default/plymouth/logo.png" /usr/share/pixmaps/anarchy.png

# Which catalog software this image's RPMs already satisfy, for
# anarchy-software's installed-(image) status. Packages are installed by now.
bash "$(dirname "$0")/generate-image-software.sh"

# Voxtype's English model, fetched with voxtype itself so the image carries
# exactly what the daemon expects. Staged in a throwaway home; only the
# model file enters the image.
voxtype_staging=$(mktemp -d)
mkdir -p "$voxtype_staging"/{home,data,config,rt}
chmod 700 "$voxtype_staging/rt"
HOME="$voxtype_staging/home" XDG_DATA_HOME="$voxtype_staging/data" XDG_CONFIG_HOME="$voxtype_staging/config" XDG_RUNTIME_DIR="$voxtype_staging/rt" voxtype setup --download --model base.en --quiet --no-post-install
install -Dm644 "$voxtype_staging/data/voxtype/models/ggml-base.en.bin" /usr/share/voxtype/models/ggml-base.en.bin
rm -rf "$voxtype_staging"
