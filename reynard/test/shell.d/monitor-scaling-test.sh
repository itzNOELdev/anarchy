#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
eval_out="$test_tmp/hyprctl-eval"
home_dir="$test_tmp/home"
state_dir="$home_dir/.local/state/reynard"
monitor_lua="$home_dir/.config/hypr/monitors.lua"
settings_file="$state_dir/monitors/settings"
timer_out="$test_tmp/timer"
try_file="$test_tmp/run/reynard/monitor-scale-try.json"
scale_log="$state_dir/monitors/scaling"

mkdir -p "$stub_bin" "$home_dir/.config/hypr"

cat >"$stub_bin/hyprctl" <<'SH'
#!/bin/bash

if [[ $1 == "monitors" && $2 == "-j" && -n $REYNARD_TEST_MONITORS_JSON ]]; then
  printf '%s' "$REYNARD_TEST_MONITORS_JSON"
elif [[ $1 == "monitors" && $2 == "-j" ]]; then
  printf '[{"name":"eDP-1","focused":true,"x":0,"y":0,"scale":%s,"width":%s,"height":%s,"refreshRate":120.0,"availableModes":["2880x1800@120.00Hz","2880x1800@60.00Hz","1920x1200@60.00Hz"]}' \
    "${REYNARD_TEST_MONITOR_SCALE:-2}" "${REYNARD_TEST_MONITOR_WIDTH:-2880}" "${REYNARD_TEST_MONITOR_HEIGHT:-1800}"
  if [[ -n $REYNARD_TEST_OTHER_MONITOR_SCALE ]]; then
    printf ',{"name":"DP-1","focused":false,"x":1440,"y":0,"scale":%s,"width":3840,"height":2160,"refreshRate":60.0,"availableModes":["3840x2160@60.00Hz","2560x1440@60.00Hz"]}' \
      "$REYNARD_TEST_OTHER_MONITOR_SCALE"
  fi
  printf ']'
elif [[ $1 == "eval" ]]; then
  printf '%s\n' "$2" >>"$REYNARD_TEST_HYPRCTL_EVAL_OUT"
else
  exit 1
fi
SH
# The timer that puts a scale back: only what it was asked to run is kept.
cat >"$stub_bin/systemd-run" <<'SH'
#!/bin/bash
[[ -z $REYNARD_TEST_NO_TIMER ]] || exit 1
printf '%s\n' "$*" >>"$REYNARD_TEST_TIMER_OUT"
SH
printf '#!/bin/bash\n' >"$stub_bin/systemctl"
chmod +x "$stub_bin"/*

# Each block starts with nothing saved and no evals; a change can eval more
# than once (a resize, then the layout closing up around it). monitors.lua is
# the user's, and only there to show it is never written.
fresh() {
  rm -f "$eval_out" "$timer_out" "$try_file" "$settings_file" "$state_dir/monitors/workspaces"
  printf '%s\n' 'hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 2 })' >"$monitor_lua"
}

# A monitor's saved mode|position|scale, and its transform, by identity.
setting() {
  awk -F'\t' -v identity="$1" '$NF == identity { print $1 "|" $2 "|" $3 }' "$settings_file" 2>/dev/null
}

saved_transform() {
  awk -F'\t' -v identity="$1" '$NF == identity && NF > 4 { print $4 }' "$settings_file" 2>/dev/null
}

run_scaling() {
  HOME="$home_dir" \
    XDG_STATE_HOME="$home_dir/.local/state" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    REYNARD_PATH="$ROOT" XDG_RUNTIME_DIR="$test_tmp/run" REYNARD_TEST_TIMER_OUT="$timer_out" \
    REYNARD_TEST_HYPRCTL_EVAL_OUT="$eval_out" \
    REYNARD_TEST_MONITOR_SCALE="${REYNARD_TEST_MONITOR_SCALE:-2}" \
    "$ROOT/bin/reynard-hyprland-monitor-scaling" "$@"
}

run_resolution() {
  HOME="$home_dir" REYNARD_PATH="$ROOT" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    REYNARD_TEST_HYPRCTL_EVAL_OUT="$eval_out" \
    "$ROOT/bin/reynard-hyprland-monitor-resolution" "$@"
}

run_layout() {
  HOME="$home_dir" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    REYNARD_TEST_HYPRCTL_EVAL_OUT="$eval_out" \
    "$ROOT/bin/reynard-hyprland-monitor-layout" "$@"
}

fresh
REYNARD_TEST_MONITOR_SCALE=2 run_scaling up
grep -F 'scale = 2.5' "$eval_out" >/dev/null || fail "monitor scaling up reaches the next button" "$(<"$eval_out")"
[[ $(setting eDP-1) == "||2.5" ]] || fail "monitor scaling up saves it" "actual: $(setting eDP-1)"
grep -F $'requested=up\tcurrent=2\tnew=2.5\tmonitor=eDP-1' "$scale_log" >/dev/null || fail "monitor scaling up writes audit log"
pass "monitor scaling up reaches the next button"

# Hyprland reports floating point values, and a scale can lie between buttons.
for from_to in "3.0000000000000004 2.5" "2.6666667 2.5" "2.25 2"; do
  fresh
  REYNARD_TEST_MONITOR_SCALE=${from_to% *} run_scaling down
  [[ $(setting eDP-1) == "||${from_to#* }" ]] || fail "monitor scaling down from ${from_to% *}" "actual: $(setting eDP-1)"
done
pass "monitor scaling down moves to the button below wherever it starts"

# 1366x768 offers 1x and 2x alone, and 1920x1080 stops before 4x, which needs
# the warning only the panel gives.
fresh
REYNARD_TEST_MONITOR_SCALE=2 REYNARD_TEST_MONITOR_WIDTH=1366 REYNARD_TEST_MONITOR_HEIGHT=768 run_scaling up
REYNARD_TEST_MONITOR_SCALE=3 REYNARD_TEST_MONITOR_WIDTH=1920 REYNARD_TEST_MONITOR_HEIGHT=1080 run_scaling up
[[ ! -e $eval_out ]] || fail "monitor scaling stops at the last comfortable button" "$(<"$eval_out")"
pass "monitor scaling stops at the last comfortable button"

fresh
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 3
grep -F 'scale = 3' "$eval_out" >/dev/null || fail "monitor scaling explicit 3x remains available"
[[ $(setting eDP-1) == "||3" ]] || fail "monitor scaling explicit 3x saves"
pass "monitor scaling explicit 3x remains available"

fresh
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 1.6
grep -F 'scale = 1.6' "$eval_out" >/dev/null || fail "monitor scaling explicit 1.6x remains available"
[[ $(setting eDP-1) == "||1.6" ]] || fail "monitor scaling explicit 1.6x saves"
pass "monitor scaling explicit 1.6x remains available"

scale=$(REYNARD_TEST_MONITOR_SCALE=3 run_scaling)
[[ $scale == "3" ]] || fail "monitor scaling reports explicit 3x scale" "actual: $scale"
pass "monitor scaling reports explicit 3x scale"

scale=$(REYNARD_TEST_MONITOR_SCALE=3.2 run_scaling)
[[ $scale == "3.2" ]] || fail "monitor scaling reports the actual non-preset scale" "actual: $scale"
pass "monitor scaling reports the actual non-preset scale"

# One the mode can't take is refused with the nearest ones, never swapped.
fresh
refused() {
  local said
  said=$(REYNARD_TEST_MONITOR_WIDTH=$2 REYNARD_TEST_MONITOR_HEIGHT=$3 run_scaling "$1" 2>&1) && fail "monitor scaling refuses $1 at $2x$3"
  [[ $said == *"$4"* ]] || fail "monitor scaling says why it refuses $1 at $2x$3" "said: $said"
  [[ ! -e $eval_out && ! -e $settings_file ]] || fail "monitor scaling changes nothing it refuses"
}
refused 3 1280 800 "2.67x and 3.2x"
refused 1.5 1366 768 "1x and 2x"
refused 0.1 1920 1080 "smallest scale is 0.25x"
refused 20 1920 1080 "largest scale here is 15x"
refused "1.5;ls" 1920 1080 "Usage"
pass "monitor scaling refuses a scale the mode can't take and names the nearest"

for typed in "1.33" "1.33x" "133%"; do
  fresh
  REYNARD_TEST_MONITOR_WIDTH=1280 REYNARD_TEST_MONITOR_HEIGHT=800 run_scaling "$typed"
  [[ $(setting eDP-1) == "||1.333333" ]] || fail "monitor scaling takes $typed" "actual: $(setting eDP-1)"
done
pass "monitor scaling takes a scale as people write it"

# A scale hard to use is only tried: not saved, with a timer to undo it that is
# there before the change. Undone, every monitor is back where it was.
fresh
REYNARD_TEST_MONITOR_SCALE=2 REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_scaling 12 >/dev/null
[[ ! -e $settings_file ]] || fail "monitor scaling saves nothing it is only trying" "$(<"$settings_file")"
grep -F 'on-active=15' "$timer_out" | grep -F 'monitor-scaling undo' >/dev/null || fail "monitor scaling sets a timer to undo it"
grep -F 'scale = 12' "$eval_out" >/dev/null || fail "monitor scaling applies the one it tries"
rm "$eval_out"
run_scaling undo
[[ $(<"$eval_out") == 'hl.monitor({ output = "eDP-1", mode = "2880x1800@120.0", position = "0x0", scale = 2 }) hl.monitor({ output = "DP-1", mode = "3840x2160@60.0", position = "1440x0", scale = 1 })' ||
  $(<"$eval_out") == 'hl.monitor({ output = "DP-1", mode = "3840x2160@60.0", position = "1440x0", scale = 1 }) hl.monitor({ output = "eDP-1", mode = "2880x1800@120.0", position = "0x0", scale = 2 })' ]] ||
  fail "monitor scaling undoes the whole change" "$(<"$eval_out")"
if run_scaling keep 2>/dev/null; then fail "monitor scaling keeps nothing after undoing"; fi
[[ ! -e $settings_file ]] || fail "monitor scaling saves nothing it undid"
pass "monitor scaling tries a scale that is hard to use and puts it back"

fresh
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 12 >/dev/null
REYNARD_TEST_MONITOR_SCALE=12 run_scaling keep
[[ $(setting eDP-1) == "||12" ]] || fail "monitor scaling saves one that is kept" "actual: $(setting eDP-1)"
if run_scaling undo 2>/dev/null; then fail "monitor scaling undoes nothing that was kept"; fi
fresh
if REYNARD_TEST_NO_TIMER=1 run_scaling 12 2>/dev/null; then fail "monitor scaling tries nothing without a way back"; fi
[[ ! -e $eval_out && ! -e $try_file ]] || fail "monitor scaling changes nothing without a way back"
pass "monitor scaling keeps one on request, and tries none without a way back"

# A second change updates the monitor's line rather than adding another, and
# the user's monitors.lua is never written.
fresh
cp "$monitor_lua" "$test_tmp/expected.lua"
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 1.6
REYNARD_TEST_MONITOR_SCALE=1.6 run_scaling 3
(( $(wc -l <"$settings_file") == 1 )) || fail "monitor scaling keeps one line per monitor" "actual: $(<"$settings_file")"
[[ $(setting eDP-1) == "||3" ]] || fail "monitor scaling updates the monitor's line"
cmp -s "$monitor_lua" "$test_tmp/expected.lua" || fail "monitor scaling leaves monitors.lua alone"
pass "monitor scaling saves one line per monitor, outside monitors.lua"

# Settings belong to the physical monitor, as monitor-workspaces names it, so
# they follow it to whatever connector a dock gives it next.
fresh
mkdir -p "$state_dir/monitors"
printf '0\teDP-1\tLG Display 0x0804\n' >"$state_dir/monitors/workspaces"
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 3
[[ $(setting "LG Display 0x0804") == "||3" ]] || fail "monitor scaling saves by the monitor's identity" "actual: $(<"$settings_file")"
[[ -z $(setting eDP-1) ]] || fail "monitor scaling doesn't save by connector when the identity is known"
pass "monitor scaling saves by the monitor's identity"

# A resolution without a rate takes the fastest one the monitor offers for it,
# and saves the mode with the scale.
fresh
run_resolution 2880x1800
grep -F 'mode = "2880x1800@120"' "$eval_out" >/dev/null || fail "monitor resolution picks the fastest rate"
pass "monitor resolution picks the fastest rate"

fresh
run_resolution 1920x1200
[[ $(setting eDP-1) == "1920x1200@60||2" ]] || fail "monitor resolution saves the mode" "actual: $(setting eDP-1)"
pass "monitor resolution saves the mode"

# Changing the scale afterwards keeps the chosen resolution.
REYNARD_TEST_MONITOR_SCALE=2 run_scaling 1.6
[[ $(setting eDP-1) == "1920x1200@60||1.6" ]] || fail "monitor scaling keeps a saved resolution" "actual: $(setting eDP-1)"
pass "monitor scaling keeps a saved resolution"

fresh
if run_resolution 1280x720 2>/dev/null; then fail "monitor resolution rejects a mode the monitor lacks"; fi
[[ ! -e $eval_out ]] || fail "monitor resolution leaves an unsupported mode unapplied"
pass "monitor resolution rejects a mode the monitor lacks"

# Each screen takes only the modes it advertises itself, whichever is focused.
fresh
REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_resolution --monitor DP-1 2560x1440
grep -F 'output = "DP-1", mode = "2560x1440@60"' "$eval_out" >/dev/null || fail "monitor resolution sets an unfocused monitor"
[[ $(setting DP-1) == "2560x1440@60|1440x0|1" ]] || fail "monitor resolution saves an unfocused monitor's mode" "actual: $(setting DP-1)"
rm -f "$eval_out"
if REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_resolution --monitor DP-1 2880x1800 2>/dev/null; then
  fail "monitor resolution rejects another screen's mode"
fi
[[ ! -e $eval_out ]] || fail "monitor resolution leaves another screen's mode unapplied"
pass "monitor resolution works per screen"

# --monitor scales that screen, whichever is focused.
fresh
REYNARD_TEST_MONITOR_SCALE=2 REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_scaling --monitor DP-1 2
grep -F 'output = "DP-1", mode = "3840x2160@60.0", position = "1440x0", scale = 2' "$eval_out" >/dev/null ||
  fail "monitor scaling sets an unfocused monitor"
[[ $(setting DP-1) == "|1440x0|2" ]] || fail "monitor scaling saves an unfocused monitor's scale" "actual: $(setting DP-1)"
scale=$(REYNARD_TEST_OTHER_MONITOR_SCALE=1.5 run_scaling --monitor DP-1)
[[ $scale == "1.5" ]] || fail "monitor scaling reports an unfocused monitor's scale" "actual: $scale"
pass "monitor scaling works per screen"

# A layout moves every monitor in one eval and saves each position, keeping a
# chosen resolution.
fresh
run_resolution 1920x1200
REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_layout eDP-1=0x0 DP-1=960x-200
grep -Fx 'hl.monitor({ output = "eDP-1", position = "0x0" }) hl.monitor({ output = "DP-1", position = "960x-200" }) ' "$eval_out" >/dev/null ||
  fail "monitor layout moves every monitor in one eval" "actual: $(<"$eval_out")"
[[ $(setting eDP-1) == "1920x1200@60|0x0|2" ]] || fail "monitor layout saves a position and keeps the mode" "actual: $(setting eDP-1)"
[[ $(setting DP-1) == "|960x-200|1" ]] || fail "monitor layout saves a monitor's position" "actual: $(setting DP-1)"
rm -f "$eval_out"
if REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_layout 'DP-1=0x0"' 2>/dev/null; then fail "monitor layout rejects a malformed position"; fi
if run_layout HDMI-A-1=0x0 2>/dev/null; then fail "monitor layout rejects an unknown monitor"; fi
[[ ! -e $eval_out ]] || fail "monitor layout applies nothing it rejects"
pass "monitor layout moves and saves every monitor's position"

# A smaller mode beside another monitor keeps its corner and pulls the monitor
# on its right in, so no gap opens: 2880x1800 at 2x spans 1440, 1920x1200 960.
fresh
REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_resolution 1920x1200
grep -F 'output = "eDP-1", mode = "1920x1200@60", position = "0x0", scale = 2' "$eval_out" >/dev/null ||
  fail "monitor resolution keeps its place beside another monitor" "actual: $(<"$eval_out")"
grep -F 'hl.monitor({ output = "DP-1", position = "960x0" })' "$eval_out" >/dev/null ||
  fail "monitor resolution moves its neighbour up to its new edge" "actual: $(<"$eval_out")"
[[ $(setting DP-1) == "|960x0|1" ]] || fail "monitor resolution saves its neighbour's new position" "actual: $(setting DP-1)"
pass "monitor resolution closes the layout up around a smaller mode"

# The resize and the moves around it are one eval, ordered so no step overlaps
# and Hyprland has nothing to warn about: a shrinking monitor resizes before its
# neighbour closes in, and a growing one waits for its neighbour to move away.
grep -F 'hl.monitor({ output = "eDP-1", mode = "1920x1200@60", position = "0x0", scale = 2 }) hl.monitor({ output = "DP-1", position = "960x0" })' "$eval_out" >/dev/null ||
  fail "monitor resolution shrinks before its neighbour closes in" "actual: $(<"$eval_out")"
fresh
REYNARD_TEST_MONITOR_SCALE=2 REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_scaling 1.6
grep -F 'hl.monitor({ output = "DP-1", position = "1800x0" }) hl.monitor({ output = "eDP-1", mode = "2880x1800@120.0", position = "0x0", scale = 1.6 })' "$eval_out" >/dev/null ||
  fail "monitor scaling grows only after its neighbour moves away" "actual: $(<"$eval_out")"
pass "monitor resizes and moves apply in one step without overlapping"

# In a row of three, the far screen moves out of the way before the middle one
# moves into its spot, and on the way back the middle one closes in first.
fresh
row='[{"name":"DP-1","x":0,"y":0,"width":100,"height":100,"scale":1},{"name":"DP-2","x":100,"y":0,"width":100,"height":100,"scale":1},{"name":"DP-3","x":200,"y":0,"width":100,"height":100,"scale":1}]'
REYNARD_TEST_MONITORS_JSON="$row" run_layout --resized DP-1 100x100 1 200x100 1 200x100@60
grep -F 'hl.monitor({ output = "DP-3", position = "300x0" }) hl.monitor({ output = "DP-2", position = "200x0" }) hl.monitor({ output = "DP-1", mode = "200x100@60"' "$eval_out" >/dev/null ||
  fail "monitor layout moves the farthest neighbour away first" "actual: $(<"$eval_out")"
fresh
row='[{"name":"DP-1","x":0,"y":0,"width":200,"height":100,"scale":1},{"name":"DP-2","x":200,"y":0,"width":100,"height":100,"scale":1},{"name":"DP-3","x":300,"y":0,"width":100,"height":100,"scale":1}]'
REYNARD_TEST_MONITORS_JSON="$row" run_layout --resized DP-1 200x100 1 100x100 1 100x100@60
grep -F 'position = "0x0", scale = 1 }) hl.monitor({ output = "DP-2", position = "100x0" }) hl.monitor({ output = "DP-3", position = "200x0" })' "$eval_out" >/dev/null ||
  fail "monitor layout closes in the nearest neighbour first" "actual: $(<"$eval_out")"
pass "monitor layout orders a row's moves so none overlaps"

run_rotate() {
  HOME="$home_dir" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    REYNARD_TEST_HYPRCTL_EVAL_OUT="$eval_out" \
    "$ROOT/bin/reynard-hyprland-monitor-rotate" "$@"
}

# A quarter turn stands the monitor on its side, and its neighbour closes in on
# the narrower monitor in the same eval: 2880x1800 at 2x spans 1440 across,
# turned it spans 900. The rotation is saved with the monitor's settings.
fresh
REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_rotate 90
grep -F 'hl.monitor({ output = "eDP-1", mode = "2880x1800@120.0", position = "0x0", scale = 2, transform = 1 }) hl.monitor({ output = "DP-1", position = "900x0" })' "$eval_out" >/dev/null ||
  fail "monitor rotate turns a monitor and closes up around it in one step" "actual: $(<"$eval_out")"
[[ $(saved_transform eDP-1) == "1" ]] || fail "monitor rotate saves the rotation" "actual: $(<"$settings_file")"
pass "monitor rotate turns a monitor beside another"

fresh
run_rotate 270
grep -F 'output = "eDP-1", mode = "2880x1800@120.0", position = "auto", scale = 2, transform = 3' "$eval_out" >/dev/null ||
  fail "monitor rotate turns a monitor on its own" "actual: $(<"$eval_out")"
rm -f "$eval_out"
if run_rotate 45 2>/dev/null; then fail "monitor rotate refuses an angle that isn't a quarter turn"; fi
[[ ! -e $eval_out ]] || fail "monitor rotate applies nothing it refuses"
pass "monitor rotate turns a lone monitor and refuses other angles"

# A line saved before rotation was saved still reads, and keeps what it had
# when a rotation is added to it.
fresh
mkdir -p "${settings_file%/*}"
printf '%s\t%s\t%s\t%s\n' "1920x1200@60" "0x0" "2" "eDP-1" >"$settings_file"
run_rotate 180
[[ $(setting eDP-1) == "1920x1200@60|0x0|2" && $(saved_transform eDP-1) == "2" ]] ||
  fail "monitor rotate keeps an older line's settings" "actual: $(<"$settings_file")"
pass "monitor rotate adds a rotation to an older saved line"

# Two screens stacked on the left of a tall one: shrinking the top-left one
# would pull the tall one left and the lower one up onto each other, so the one
# that can go back does, and nothing overlaps.
fresh
REYNARD_TEST_MONITORS_JSON='[{"name":"DP-1","x":0,"y":0,"width":100,"height":100,"scale":1},{"name":"DP-2","x":100,"y":0,"width":100,"height":200,"scale":1},{"name":"DP-3","x":0,"y":100,"width":100,"height":100,"scale":1}]' \
  run_layout --resized DP-1 100x100 1 100x100 2
grep -F 'hl.monitor({ output = "DP-2", position = "100x0" }) hl.monitor({ output = "DP-3", position = "0x50" })' "$eval_out" >/dev/null ||
  fail "monitor layout keeps neighbours from piling onto each other" "actual: $(<"$eval_out")"
pass "monitor layout keeps neighbours from piling onto each other"

# With a fourth screen beyond the tall one, neither overlapping screen can go
# back until the far one, which overlaps nothing, frees the tall one's spot.
fresh
REYNARD_TEST_MONITORS_JSON='[{"name":"DP-1","x":0,"y":0,"width":1000,"height":1000,"scale":1},{"name":"DP-2","x":1000,"y":0,"width":1000,"height":2000,"scale":1},{"name":"DP-3","x":0,"y":1000,"width":1000,"height":1000,"scale":1},{"name":"DP-4","x":2000,"y":0,"width":1000,"height":2000,"scale":1}]' \
  run_layout --resized DP-1 1000x1000 1 1000x1000 2
grep -F 'hl.monitor({ output = "DP-2", position = "1000x0" }) hl.monitor({ output = "DP-3", position = "0x500" }) hl.monitor({ output = "DP-4", position = "2000x0" })' "$eval_out" >/dev/null ||
  fail "monitor layout untangles a pile-up a third screen blocks" "actual: $(<"$eval_out")"
pass "monitor layout untangles a pile-up a third screen blocks"

# The saved settings are read back on every config load, so a value out of
# place (here a flag it doesn't know, shifting a connector into the scale)
# saves nothing.
fresh
if HOME="$home_dir" PATH="$stub_bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-hyprland-monitor-persist" --other eDP-1 2 2>/dev/null; then
  fail "monitor persist refuses a setting with a value out of place"
fi
[[ ! -e $settings_file ]] || fail "monitor persist saves nothing when it refuses"
pass "monitor persist refuses a setting that would misconfigure the monitor"

fresh
REYNARD_TEST_OTHER_MONITOR_SCALE=1 run_scaling 1.6
HOME="$home_dir" PATH="$stub_bin:$ROOT/bin:$PATH" REYNARD_TEST_HYPRCTL_EVAL_OUT="$eval_out" "$ROOT/bin/reynard-hyprland-monitor-persist" --forget eDP-1
[[ -z $(setting eDP-1) && -n $(setting DP-1) ]] || fail "monitor persist forgets one monitor and no other" "$(<"$settings_file")"
pass "monitor persist forgets one monitor's settings"
