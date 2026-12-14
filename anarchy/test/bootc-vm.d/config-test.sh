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

assert_theme_rendered() {
  local expected_accent=$1 expected_name=${2:-}
  local rendered_accent
  rendered_accent=$(root_vm runuser -u "$session_user" -- bash -ec 'sed -n "s/^accent = \"\(.*\)\"/\1/p" "$HOME/.local/state/anarchy/current/theme/colors.toml" | head -n 1')
  if [[ $rendered_accent != "$expected_accent" ]]; then
    printf '%s got theme accent %s, expected %s\n' "$session_user" "$rendered_accent" "$expected_accent" >&2
    return 1
  fi
  if [[ -n $expected_name ]]; then
    local actual_name
    actual_name=$(root_vm runuser -u "$session_user" -- bash -ec 'cat "$HOME/.local/state/anarchy/current/theme.name"')
    if [[ $actual_name != "$expected_name" ]]; then
      printf '%s got theme.name %s, expected %s\n' "$session_user" "$actual_name" "$expected_name" >&2
      return 1
    fi
  else
    root_vm runuser -u "$session_user" -- bash -ec 'test ! -e "$HOME/.local/state/anarchy/current/theme.name"'
  fi
  printf 'ok - %s renders theme accent %s (%s)\n' "$session_user" "$expected_accent" "${expected_name:-default}"
}

vm_theme=${ANARCHY_VM_THEME:-gruvbox}
image_a_default_accent=$(root_vm sed -n 's/^accent = "\(.*\)"/\1/p' /usr/share/anarchy/themes/tokyo-night/colors.toml | head -n 1)
image_a_theme_accent=$(root_vm sed -n 's/^accent = "\(.*\)"/\1/p' "/usr/share/anarchy/themes/$vm_theme/colors.toml" | head -n 1)
[[ -n $image_a_default_accent && -n $image_a_theme_accent ]]

root_vm runuser -u seasoned -- bash -ec '
  mkdir -p "$HOME/.config/hypr"
  printf "%s\n" "hl.config({ general = { gaps_in = 0 } })" >"$HOME/.config/hypr/looknfeel.lua"
'
override_hash=$(root_vm runuser -u seasoned -- bash -ec 'sha256sum "$HOME/.config/hypr/looknfeel.lua"')

login_as fresh
assert_gap "$initial_gap"
assert_theme_rendered "$image_a_default_accent"
[[ $(session_vm anarchy-theme-current) == "Tokyo Night" ]]
logout_to_greeter
login_as seasoned
assert_gap 0
session_vm env ANARCHY_THEME_WAIT=1 anarchy-theme-set "$vm_theme"
assert_theme_rendered "$image_a_theme_accent" "$vm_theme"
logout_to_greeter

# A loopback registry is used only by the disposable VM. A real registry keeps
# its normal TLS and trust policy.
registry=${target%%/*}
if [[ $registry =~ ^10\.0\.2\.2:[0-9]+$ ]]; then
  root_vm bash -ec '
    printf "[[registry]]\nlocation = \"%s\"\ninsecure = true\n" "$1" >/etc/containers/registries.conf.d/99-anarchy-vm.conf
  ' bash "$registry"
fi

initial_image=$(root_vm bootc status --format json | jq -er '.status.booted.image.image.image')
boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
root_vm bootc switch "$target"
root_vm systemctl --no-block reboot || true
rebooted() {
  local current
  current=$(ssh_vm cat /proc/sys/kernel/random/boot_id 2>/dev/null) && [[ $current != "$boot_id" ]]
}
wait_for 300 rebooted
root_vm bootc status --format json | jq -e --arg target "$target" '.status.booted.image.image.image == $target' >/dev/null

image_b_theme_accent=$(root_vm sed -n 's/^accent = "\(.*\)"/\1/p' "/usr/share/anarchy/themes/$vm_theme/colors.toml" | head -n 1)
[[ -n $image_b_theme_accent && $image_b_theme_accent != "$image_a_theme_accent" ]]

login_as fresh
assert_gap "$updated_gap"
assert_theme_rendered "$image_a_default_accent"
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
assert_theme_rendered "$image_b_theme_accent" "$vm_theme"
qmp screenshot "$out/seasoned-after-upgrade.png"
[[ $(root_vm runuser -u seasoned -- bash -ec 'sha256sum "$HOME/.config/hypr/looknfeel.lua"') == "$override_hash" ]]
printf '%s\n' 'ok - image upgrade preserved the original user override'
logout_to_greeter

boot_id=$(ssh_vm cat /proc/sys/kernel/random/boot_id)
root_vm bootc rollback
root_vm systemctl --no-block reboot || true
wait_for 300 rebooted
root_vm bootc status --format json | jq -e --arg initial "$initial_image" '.status.booted.image.image.image == $initial' >/dev/null

login_as seasoned
assert_gap 0
assert_theme_rendered "$image_a_theme_accent" "$vm_theme"
qmp screenshot "$out/seasoned-after-rollback.png"
[[ $(root_vm runuser -u seasoned -- bash -ec 'sha256sum "$HOME/.config/hypr/looknfeel.lua"') == "$override_hash" ]]
printf '%s\n' 'ok - rollback restored the original image theme rendering and kept user overrides'
logout_to_greeter

login_as fresh
assert_gap "$initial_gap"
assert_theme_rendered "$image_a_default_accent"
root_vm runuser -u fresh -- bash -ec '
  for path in anarchy hypr uwsm; do
    [[ ! -e $HOME/.config/$path && ! -L $HOME/.config/$path ]]
  done
'
printf '%s\n' 'ok - rollback keeps fresh home unseeded'
