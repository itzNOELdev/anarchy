#!/bin/bash
# Sourced by test/bootc-vm. The second image must be reachable from the guest.

target=${ANARCHY_VM_CONFIG_IMAGE:-}
if [[ -z $target ]]; then
  echo 'skip - config upgrade requires ANARCHY_VM_CONFIG_IMAGE'
  return 0
fi

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

initial_gap=5
updated_gap=${ANARCHY_VM_CONFIG_GAP:-9}
[[ $updated_gap =~ ^[0-9]+$ && $updated_gap != "$initial_gap" ]]

login_as() {
  session_user=$1
  root_vm /usr/share/anarchy/bin/anarchy-system-login "$session_user"
  root_vm systemctl restart greetd
  wait_for 100 greeter_visible
  type_password
  wait_for 100 shell_ready
}

assert_gap() {
  local gap=$1 actual
  actual=$(session_vm hyprctl -j getoption general:gaps_in | jq -er .css)
  if [[ $actual != "$gap $gap $gap $gap" ]]; then
    printf '%s got gaps_in %s, expected %s on all sides\n' "$session_user" "$actual" "$gap" >&2
    return 1
  fi
  printf 'ok - %s uses gaps_in %s\n' "$session_user" "$gap"
}

logout_to_greeter() {
  session_vm uwsm stop
  wait_for 100 greeter_visible
}

root_vm runuser -u seasoned -- bash -ec '
  mkdir -p "$HOME/.config/hypr"
  printf "%s\n" "hl.config({ general = { gaps_in = 0 } })" >"$HOME/.config/hypr/looknfeel.lua"
'
override_hash=$(root_vm runuser -u seasoned -- bash -ec 'sha256sum "$HOME/.config/hypr/looknfeel.lua"')

login_as fresh
assert_gap "$initial_gap"
logout_to_greeter
login_as seasoned
assert_gap 0
logout_to_greeter

# A loopback registry is used only by the disposable VM. A real registry keeps
# its normal TLS and trust policy.
registry=${target%%/*}
if [[ $registry =~ ^10\.0\.2\.2:[0-9]+$ ]]; then
  root_vm bash -ec '
    printf "[[registry]]\nlocation = \"%s\"\ninsecure = true\n" "$1" >/etc/containers/registries.conf.d/99-anarchy-vm.conf
  ' bash "$registry"
fi

boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
root_vm bootc switch "$target"
root_vm systemctl --no-block reboot || true
rebooted() {
  local current
  current=$(ssh_vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [[ $current != "$boot_id" ]]
}
wait_for 300 rebooted
root_vm bootc status --format json | jq -e --arg target "$target" '.status.booted.image.image.image == $target' >/dev/null

login_as fresh
assert_gap "$updated_gap"
wait_for 30 session_vm anarchy-notification-wait 2
session_vm busctl --user get-property org.freedesktop.portal.Desktop \
  /org/freedesktop/portal/desktop org.freedesktop.portal.ScreenCast version
qmp screenshot "$out/fresh-after-upgrade.png"
logout_to_greeter
root_vm runuser -u fresh -- bash -ec '
  for path in anarchy hypr uwsm; do
    [[ ! -e $HOME/.config/$path && ! -L $HOME/.config/$path ]]
  done
'
printf '%s\n' 'ok - fresh still has no seeded Anarchy configuration'

login_as seasoned
assert_gap 0
[[ $(root_vm runuser -u seasoned -- bash -ec 'sha256sum "$HOME/.config/hypr/looknfeel.lua"') == "$override_hash" ]]
printf '%s\n' 'ok - image upgrade preserved the original user override'
