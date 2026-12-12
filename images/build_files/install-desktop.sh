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
# pacman and mkinitcpio configs have no place on a bootc image.
rm -rf "$DEST/default/pacman" "$DEST/default/libalpm"
# Start the router in its installed bin directory so it can discover its
# commands. The router also supports symlinks that deliberately select another
# command directory.
rm -f /usr/bin/anarchy
cat >/usr/bin/anarchy <<'ROUTER'
#!/bin/bash
exec /usr/share/anarchy/bin/anarchy "$@"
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
place "$SRC/etc/systemd/system" /usr/lib/systemd/system
place "$SRC/etc/systemd/user" /usr/lib/systemd/user
place "$SRC/etc/NetworkManager/conf.d" /usr/lib/NetworkManager/conf.d
place "$SRC/etc/NetworkManager/dispatcher.d" /usr/lib/NetworkManager/dispatcher.d
place "$SRC/etc/pipewire" /usr/share/pipewire

# The boot splash's Plymouth replacement units wait for rouse to be in the
# initramfs (the boot splash task); until then Plymouth draws boot and
# shutdown.
rm -f /usr/lib/systemd/system/plymouth-{halt,kexec,poweroff,reboot}.service \
  /usr/lib/systemd/system/anarchy-shutdown-splash.service \
  /usr/lib/systemd/system/anarchy-splash-hold.service \
  /usr/lib/systemd/system/greetd.service.d/20-anarchy-shutdown-splash.conf \
  /usr/lib/systemd/system/session-.scope.d/10-anarchy-shutdown-splash.conf \
  /usr/lib/systemd/system/user@.service.d/30-anarchy-shutdown-splash.conf
# A whole-unit override (a drop-in can't clear After=) belongs in /etc, where
# it overrides systemd's own unit instead of replacing a packaged file.
install -d /etc/systemd/system
mv /usr/lib/systemd/system/systemd-user-sessions.service /etc/systemd/system/

# Fixed /etc paths.
install -d /etc/pam.d /etc/security /etc/sudoers.d /etc/mise/conf.d /etc/xdg/kitty /etc/xkb
install -m644 "$SRC/etc/security/faillock.conf" /etc/security/faillock.conf
install -m440 "$SRC"/etc/sudoers.d/* /etc/sudoers.d/
install -m644 "$SRC"/etc/mise/conf.d/* /etc/mise/conf.d/
install -m644 "$SRC/etc/xdg/kitty/kitty.conf" /etc/xdg/kitty/kitty.conf
cp -a "$SRC/etc/xkb/." /etc/xkb/
install -Dm644 "$SRC/etc/fastfetch/config.jsonc" /etc/fastfetch/config.jsonc
install -Dm644 "$SRC/etc/gnupg/dirmngr.conf" /etc/gnupg/dirmngr.conf
install -m644 "$SRC"/etc/cups/* /etc/cups/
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
