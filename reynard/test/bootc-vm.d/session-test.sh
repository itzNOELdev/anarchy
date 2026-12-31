#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. QMP sends input to the real seat.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

expect() {
  local description=$1
  shift
  if "$@"; then
    printf 'ok - %s\n' "$description"
  else
    printf 'not ok - %s\n' "$description" >&2
    return 1
  fi
}

session_failures=0
check() {
  expect "$@" || session_failures=$((session_failures + 1))
}

one_shell() {
  [[ $(root_vm pgrep -u fresh -cx quickshell) == 1 ]]
}

session_env() {
  session_vm bash -ec '
    [[ $REYNARD_PATH == /usr/share/reynard ]]
    [[ $XDG_CURRENT_DESKTOP == Hyprland ]]
    [[ -S $XDG_RUNTIME_DIR/$WAYLAND_DISPLAY ]]
    errors=$(hyprctl configerrors)
    [[ -z $errors ]] || { printf "%s\n" "$errors" >&2; exit 1; }
  '
}

portals_answer() {
  local interface
  for interface in FileChooser ScreenCast; do
    session_vm busctl --user get-property org.freedesktop.portal.Desktop \
      /org/freedesktop/portal/desktop "org.freedesktop.portal.$interface" version >/dev/null || return
  done
}

keyring_unlocked() {
  session_vm timeout 15 bash -ec '
    token="bootc-vm-$$"
    trap '\''secret-tool clear test "$token"'\'' EXIT
    printf %s reynard | secret-tool store --label="Reynard VM keyring test" test "$token"
    [[ $(secret-tool lookup test "$token") == reynard ]]
  '
}

capture_and_clipboard() {
  qmp keys meta_l-ctrl-alt-c || return
  wait_for 15 session_vm bash -c 'hyprctl layers | grep -i snare >/dev/null' || return
  qmp keys ctrl-a || return
  session_vm bash -ec '
    for (( attempt = 0; attempt < 10; attempt++ )); do
      if [[ $(wl-paste --list-types) == *image/png* ]] &&
        jq -e '\''any(.[]; .mime == "image/png")'\'' "$HOME/.local/state/reynard/clipboard-history.json" >/dev/null; then
        break
      fi
      sleep 1
    done
    (( attempt < 10 ))
    shopt -s nullglob
    pictures=$(xdg-user-dir PICTURES)
    files=("$pictures"/Screenshots/*.png)
    printf "Screenshot directory: %s\n" "$pictures/Screenshots"
    (( ${#files[@]} > 0 ))
    test -s "${files[0]}"
  '
}

screen_recording() {
  if ! session_vm timeout 40 env REYNARD_SCREENRECORD_DEBUG=true reynard capture screenrecording --fullscreen ||
    ! session_vm reynard capture screenrecording --status; then
    session_vm bash -c 'cat "$XDG_RUNTIME_DIR/reynard-screenrecord.log"' >&2 || true
    return 1
  fi
  qmp keys meta_l-spc || return
  sleep 2
  qmp keys esc || return
  if ! session_vm timeout 30 reynard capture screenrecording --stop-recording; then
    session_vm bash -c 'cat "$XDG_RUNTIME_DIR/reynard-screenrecord.log"' >&2 || true
    return 1
  fi
  session_vm bash -ec '
    videos=$(xdg-user-dir VIDEOS)
    shopt -s nullglob
    recordings=("$videos"/screenrecording-*.mp4)
    (( ${#recordings[@]} > 0 ))
    ffprobe -v error -select_streams v:0 -show_entries stream=codec_type \
      -of default=nw=1:nk=1 "${recordings[0]}" | grep -Fxq video
    cat -- "${recordings[0]}"
  ' >"$out/recording.mp4"
}

lock_status() {
  session_vm reynard-shell lock status | jq -e "$1" >/dev/null
}

# Fedora's own policy denies systemd-hostnamed these two on every boot, an
# unmodified fedora-bootc image included (docs/porting/upstream-reports.md).
# They are reported, not failed, so the check still catches anything new.
KNOWN_FEDORA_AVC='comm="systemd-hostnam".*(name="dbus".*tcontext=system_u:object_r:system_dbusd_var_run_t:s0 tclass=dir|name="default-hostname".*tcontext=system_u:object_r:init_var_run_t:s0 tclass=file)'

no_avc_denials() {
  local prefix=$1 audit_status=0 journal_status=0 denials unexpected
  root_vm ausearch --start boot -m AVC,USER_AVC >"$out/$prefix-audit.log" 2>&1 || audit_status=$?
  root_vm journalctl --boot --quiet --no-pager --grep 'avc: +denied.*permissive=0' \
    >"$out/$prefix-journal.log" 2>&1 || journal_status=$?
  if (( audit_status > 1 || journal_status > 1 )); then
    cat "$out/$prefix-audit.log" "$out/$prefix-journal.log" >&2
    return 1
  fi
  denials=$(grep -hE 'type=(USER_)?AVC|avc: +denied' "$out/$prefix-audit.log" "$out/$prefix-journal.log" || true)
  unexpected=$(grep -Ev "$KNOWN_FEDORA_AVC" <<<"$denials" || true)
  if [[ -n $unexpected ]]; then
    printf '%s\n' "$unexpected" >&2
    return 1
  fi
  if [[ -n $denials ]]; then
    echo "# known Fedora hostnamed denials (docs/porting/upstream-reports.md)"
  fi
}

expect "greetd shows the Reynard greeter" wait_for 100 greeter_visible
sleep 2
qmp screenshot "$out/greeter.png"
type_password
expect "fresh reaches the desktop" wait_for 100 shell_ready
check "one Quickshell per login" one_shell
check "UWSM publishes the Reynard session environment" session_env
check "FileChooser and ScreenCast portals answer" wait_for 30 portals_answer
check "the password login unlocks Secret Service" keyring_unlocked
# foot, Qt and others need it; the image sets no locale of its own.
check "the session has a UTF-8 locale" session_vm bash -c '[[ $(locale charmap) == "UTF-8" ]]'
check "first login finishes Reynard's first-run" wait_for 90 session_vm \
  bash -c 'test -e "$HOME/.local/state/reynard/done/first-run-user"'
check "the session runs Reynard's always-on user services" wait_for 30 session_vm \
  systemctl --user is-active --quiet reynard-sleep-lock.service reynard-fcitx5.service reynard-crash-watch.service reynard-backstage.service
expect "the desktop starts the notification service" wait_for 30 session_vm reynard-notification-wait 2
qmp screenshot "$out/desktop.png"

qmp keys meta_l-spc
sleep 1
qmp screenshot "$out/menu.png"
qmp keys esc meta_l-alt-spc
sleep 1
qmp screenshot "$out/launcher.png"
qmp keys esc
session_vm reynard-notification-send "Reynard VM test"
sleep 1
qmp screenshot "$out/notification.png"

check "the screenshot binding saves a PNG and adds it to the clipboard history" capture_and_clipboard
check "screen recording produces video" screen_recording
qmp keys meta_l-ctrl-l
expect "the lock binding secures the session" wait_for 10 lock_status '.secure'
qmp screenshot "$out/lock.png"
type_password
expect "the account password unlocks the session" wait_for 15 lock_status '.locked == false'

session_vm uwsm stop
expect "logout returns to greetd" wait_for 40 greeter_visible
check "fresh's configuration remains unseeded" root_vm bash -ec '
  home=$(getent passwd fresh | cut -d: -f6)
  for path in reynard hypr uwsm; do
    if [[ -e $home/.config/$path || -L $home/.config/$path ]]; then
      # What wrote it, and when, against the first-run log beside it.
      find "$home/.config/$path" -maxdepth 2 -printf "%TT %p\n"
      find "$home/.config/$path" -maxdepth 2 -type f -size -16k -exec sh -c "echo \"--- \$1\"; cat \"\$1\"" sh {} \;
      tail -n 20 "$home/.local/state/reynard/first-run.log" 2>/dev/null || true
      exit 1
    fi
  done
'
sleep 2
type_password
expect "fresh can log in again without duplicate shells" wait_for 100 shell_ready
check "relogin runs exactly one shell" one_shell
check "relogin has no failed user units" session_vm bash -ec '
  [[ -z $(systemctl --user --failed --no-legend) ]]
'
check "SELinux stays enforcing" root_vm bash -ec '[[ $(getenforce) == Enforcing ]]'
check "the boot produced no SELinux denials" no_avc_denials selinux-password

# greetd runs its initial session only once per boot. Reboot with autologin
# assigned to an account that has never unlocked a keyring with a password.
boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
root_vm /usr/share/reynard/bin/reynard-system-login seasoned --autologin
root_vm systemctl --no-block reboot || true
rebooted() {
  local current
  current=$(ssh_vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) &&
    [[ $current != "$boot_id" ]]
}
expect "the guest reboots for the autologin check" wait_for 180 rebooted
session_user=seasoned
expect "greetd autologin starts the seasoned desktop" wait_for 100 shell_ready
check "autologin can use Secret Service without a prompt" keyring_unlocked
check "autologin boot produced no SELinux denials" no_avc_denials selinux-autologin

# Later scenarios start from the login screen, signing in fresh.
boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
root_vm /usr/share/reynard/bin/reynard-system-login fresh
root_vm systemctl --no-block reboot || true
expect "the guest reboots to the login screen" wait_for 180 rebooted
session_user=fresh
expect "greetd shows the login screen again" wait_for 100 greeter_visible
(( session_failures == 0 ))
