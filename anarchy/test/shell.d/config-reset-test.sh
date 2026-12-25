#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf -- "$test_tmp"' EXIT
export HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/home/.config" ANARCHY_PATH="$ROOT"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH" SENT="$test_tmp/sent"
hypr="$XDG_CONFIG_HOME/hypr"
mkdir -p "$test_tmp/bin" "$hypr"
printf '#!/bin/bash\nprintf "%%s\\n" "$@" >"$SENT"\n' >"$test_tmp/bin/anarchy-notification-send"
chmod +x "$test_tmp/bin/anarchy-notification-send"

echo 'my binds' >"$hypr/bindings.lua"
echo 'my look' >"$hypr/looknfeel.lua"
anarchy-config-reset-notify hyprland
[[ ! -e $hypr/bindings.lua && ! -e $hypr/looknfeel.lua ]] || fail "a reset moves every Hyprland override aside" "$(ls "$hypr")"

# The Undo button's own command: from its label to the next button.
mapfile -t undo < <(sed -n '/^anarchy-config-undo$/,/^--action$/p' "$SENT" | grep -vx -- --action)
(( ${#undo[@]} == 4 )) || fail "Undo names both backups" "$(cat "$SENT")"

echo 'typed since' >"$hypr/bindings.lua"
"${undo[@]}"
[[ $(<"$hypr/bindings.lua") == "my binds" && $(<"$hypr/looknfeel.lua") == "my look" ]] ||
  fail "Undo puts the old configs back" "$(tail -n +1 "$hypr"/*)"
grep -qx 'typed since' "$hypr"/bindings.lua.bak.* || fail "Undo keeps what was changed since the reset"
pass "a config reset can be undone from its notification"

rm "$hypr"/*
anarchy-config-reset-notify hyprland
! grep -qx anarchy-config-undo "$SENT" || fail "nothing to reset offers no Undo" "$(cat "$SENT")"
pass "a reset with nothing to do says so"
