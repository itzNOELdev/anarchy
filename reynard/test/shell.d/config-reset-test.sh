#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf -- "$test_tmp"' EXIT
export HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/home/.config" REYNARD_PATH="$ROOT"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH" SENT="$test_tmp/sent"
hypr="$XDG_CONFIG_HOME/hypr"
mkdir -p "$test_tmp/bin" "$hypr"
printf '#!/bin/bash\nprintf "%%s\\n" "$@" >"$SENT"\n' >"$test_tmp/bin/reynard-notification-send"
chmod +x "$test_tmp/bin/reynard-notification-send"

echo 'my binds' >"$hypr/bindings.lua"
echo 'my look' >"$hypr/looknfeel.lua"
reynard-config-reset-notify hyprland
[[ ! -e $hypr/bindings.lua && ! -e $hypr/looknfeel.lua ]] || fail "a reset moves every Hyprland override aside" "$(ls "$hypr")"

# The Undo button's own command: from its label to the next button.
mapfile -t undo < <(sed -n '/^reynard-config-undo$/,/^--action$/p' "$SENT" | grep -vx -- --action)
(( ${#undo[@]} == 4 )) || fail "Undo names both backups" "$(cat "$SENT")"

echo 'typed since' >"$hypr/bindings.lua"
"${undo[@]}"
[[ $(<"$hypr/bindings.lua") == "my binds" && $(<"$hypr/looknfeel.lua") == "my look" ]] ||
  fail "Undo puts the old configs back" "$(tail -n +1 "$hypr"/*)"
grep -qx 'typed since' "$hypr"/bindings.lua.bak.* || fail "Undo keeps what was changed since the reset"
pass "a config reset can be undone from its notification"

# Two resets and a person's own copy: the newest backup and theirs are left.
rm "${hypr:?}"/*
echo 'my own copy' >"$hypr/bindings.lua.bak.1"
for version in first second; do
  echo "$version" >"$hypr/bindings.lua"
  reynard-config-reset hypr/bindings >/dev/null
done
backups=("$hypr"/bindings.lua.bak.*)
[[ ${#backups[@]} == 2 && $(cat "${backups[@]}" | sort) == $'my own copy\nsecond' ]] ||
  fail "a reset keeps only the newest backup" "$(tail -n +1 "${backups[@]}")"
pass "a reset keeps only the newest backup"

rm "$hypr"/*
reynard-config-reset-notify hyprland
! grep -qx reynard-config-undo "$SENT" || fail "nothing to reset offers no Undo" "$(cat "$SENT")"
pass "a reset with nothing to do says so"
