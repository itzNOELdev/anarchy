#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# Every shell animation runs for Style.duration(ms), which is 0 once
# `reynard toggle animations` has turned Hyprland's animations off, so a bare
# number keeps moving on the machines that asked for stillness
# (agents/skills/motion.md). A `duration:` opening a line or following `{` or
# `;` is an animation's; the OSD's `property int duration` and JS objects such
# as `{ icon: …, duration: 0 }` are not.
bare=$(grep -rnE --include='*.qml' '(^|[{;])\s*duration:\s*[0-9]' "$ROOT/shell" || true)
[[ -z $bare ]] ||
  fail "every shell animation duration goes through Style.duration()" "$bare"
pass "every shell animation duration goes through Style.duration()"

# `reynard motion` writes the user's shell.toml, which Hyprland's own fades of
# the overlays read too, and leaves the rest of the file alone.
motion_home=$(mktemp -d)
trap 'rm -rf "$motion_home"' EXIT
mkdir -p "$motion_home/bin" "$motion_home/.config/reynard" "$motion_home/.local/state/reynard/current/theme"
printf '#!/bin/bash\n' >"$motion_home/bin/reynard-restart-hyprctl"
chmod +x "$motion_home/bin/reynard-restart-hyprctl"
printf '[font]\nbase-size = 15\n\n[motion] # mine\nopen = 200\n\n[bar]\nopen = 3\n' >"$motion_home/.config/reynard/shell.toml"
printf '[motion]\nclose = 40\n' >"$motion_home/.local/state/reynard/current/theme/shell.toml"
in_home() {
  env -u XDG_CONFIG_HOME -u XDG_STATE_HOME HOME="$motion_home" REYNARD_PATH="$ROOT" PATH="$motion_home/bin:$ROOT/bin:$PATH" "$@"
}
overlay_fades() {
  in_home lua - <<'LUA'
package.path = os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path
hl = { animation = function(a) if a.leaf:match("Layers") == nil and os.getenv("LEAVES") ~= "windows" then return end io.write(a.leaf, " ", tostring(a.enabled), " ", a.speed, "\n") end }
require("default.hypr.motion")
LUA
}
[[ $(in_home reynard-motion) == $'speed: custom\nopen: 200 ms\nclose: 40 ms\nsize: 98%\nwindow-open: 328 ms\nwindow-close: 119 ms' ]] || fail "motion shows the theme's values under the user's" "$(in_home reynard-motion)"
[[ $(overlay_fades) == $'fadeLayersIn true 2.0\nfadeLayersOut true 0.4' ]] || fail "overlays fade at the same pace" "$(overlay_fades)"
in_home reynard-motion instant
[[ $(in_home reynard-motion | head -n 1) == "speed: instant" && $(LEAVES=windows overlay_fades) != *true* ]] || fail "instant fades nothing" "$(overlay_fades)"
! in_home reynard-motion open 501 2>/dev/null || fail "motion refuses a time out of range"
in_home reynard-motion default
# What Hyprland's own look had before these could be set.
[[ $(LEAVES=windows overlay_fades | grep -v Layers) == $'windowsIn true 3.28\nfadeIn true 1.38\nwindowsOut true 1.19\nfadeOut true 1.17' ]] || fail "windows open at Reynard's own pace by default" "$(LEAVES=windows overlay_fades)"
[[ $(<"$motion_home/.config/reynard/shell.toml") == $'[font]\nbase-size = 15\n\n[motion] # mine\n\n[bar]\nopen = 3' ]] ||
  fail "motion leaves the rest of shell.toml alone" "$(<"$motion_home/.config/reynard/shell.toml")"
pass "reynard motion sets one pace for the shell, its overlays and the apps"
