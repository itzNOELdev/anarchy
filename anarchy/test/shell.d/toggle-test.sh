#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=""

export PATH="$ROOT/bin:$PATH"

cleanup() {
  if [[ -n $TMPDIR && -d $TMPDIR ]]; then
    rm -rf "$TMPDIR"
  fi
}
trap cleanup EXIT

TMPDIR=$(mktemp -d)
test_home="$TMPDIR/home"
flag="$test_home/.local/state/anarchy/toggles/example"
bar_flag="$test_home/.local/state/anarchy/toggles/bar-off"

HOME="$test_home" anarchy-toggle example on
[[ -f $flag ]] || fail "generic toggle enables explicit on state"
pass "generic toggle enables explicit on state"

HOME="$test_home" anarchy-toggle example on
[[ -f $flag ]] || fail "generic toggle on is idempotent"
pass "generic toggle on is idempotent"

HOME="$test_home" anarchy-toggle example off
[[ ! -f $flag ]] || fail "generic toggle disables explicit off state"
pass "generic toggle disables explicit off state"

HOME="$test_home" anarchy-toggle example
[[ -f $flag ]] || fail "generic toggle flips disabled state on"
pass "generic toggle flips disabled state on"

HOME="$test_home" anarchy-toggle example toggle
[[ ! -f $flag ]] || fail "generic toggle flips enabled state off"
pass "generic toggle flips enabled state off"

HOME="$test_home" anarchy-toggle-bar on
[[ -f $bar_flag ]] || fail "bar on enables bar-off toggle"
pass "bar on enables bar-off toggle"

HOME="$test_home" anarchy-toggle-bar on
[[ -f $bar_flag ]] || fail "bar on is idempotent"
pass "bar on is idempotent"

HOME="$test_home" anarchy-toggle-bar off
[[ ! -f $bar_flag ]] || fail "bar off disables bar-off toggle"
pass "bar off disables bar-off toggle"

# The gaps half of full screen copies a flag file in and reloads Hyprland, so
# give it this checkout to copy from and a hyprctl that answers without a
# compositor.
export ANARCHY_PATH="$ROOT"
stub_bin="$TMPDIR/bin"
mkdir -p "$stub_bin"
printf '#!/bin/bash\nexit 0\n' >"$stub_bin/hyprctl"
chmod +x "$stub_bin/hyprctl"
export PATH="$stub_bin:$PATH"

gaps_flag="$test_home/.local/state/anarchy/toggles/hypr/window-no-gaps.lua"

HOME="$test_home" anarchy-toggle-fullscreen-desktop
[[ -f $bar_flag && -f $gaps_flag ]] || fail "fullscreen toggle hides the bar and the gaps together"
pass "fullscreen toggle hides the bar and the gaps together"

HOME="$test_home" anarchy-toggle-fullscreen-desktop
[[ ! -f $bar_flag && ! -f $gaps_flag ]] || fail "fullscreen toggle restores the bar and the gaps together"
pass "fullscreen toggle restores the bar and the gaps together"

HOME="$test_home" anarchy-toggle-bar on
HOME="$test_home" anarchy-toggle-fullscreen-desktop
[[ -f $bar_flag && -f $gaps_flag ]] || fail "fullscreen toggle pulls a half-hidden desktop into full screen"
pass "fullscreen toggle pulls a half-hidden desktop into full screen"

HOME="$test_home" anarchy-toggle-fullscreen-desktop off
[[ ! -f $bar_flag && ! -f $gaps_flag ]] || fail "fullscreen off leaves full screen"
pass "fullscreen off leaves full screen"

HOME="$test_home" anarchy-toggle-fullscreen-desktop on
[[ -f $bar_flag && -f $gaps_flag ]] || fail "fullscreen on enters full screen"
pass "fullscreen on enters full screen"

rm -f "$gaps_flag"

gaps_state=$(HOME="$test_home" anarchy-hyprland-window-gaps-toggle)
[[ -f $gaps_flag && $gaps_state == "off" ]] ||
  fail "window gaps toggle reports off when disabling gaps" "state=$gaps_state"
pass "window gaps toggle reports off when disabling gaps"

gaps_state=$(HOME="$test_home" anarchy-hyprland-window-gaps-toggle)
[[ ! -f $gaps_flag && $gaps_state == "on" ]] ||
  fail "window gaps toggle reports on when restoring gaps" "state=$gaps_state"
pass "window gaps toggle reports on when restoring gaps"

status=0
gaps_state=$(HOME="$test_home" ANARCHY_PATH="$TMPDIR/missing" anarchy-hyprland-window-gaps-toggle 2>/dev/null) || status=$?
(( status != 0 )) && [[ -z $gaps_state && ! -f $gaps_flag ]] ||
  fail "window gaps toggle propagates failure without reporting a state" "status=$status state=$gaps_state"
pass "window gaps toggle propagates failure without reporting a state"

# The flag records animations being off, so on and off are the other way round.
printf '#!/bin/bash\nexit 0\n' >"$stub_bin/anarchy-notification-send"
chmod +x "$stub_bin/anarchy-notification-send"
animations_flag="$test_home/.local/state/anarchy/toggles/hypr/no-animations.lua"

HOME="$test_home" anarchy-toggle-animations off
[[ -f $animations_flag ]] || fail "animations off places the no-animations flag"
HOME="$test_home" anarchy-toggle-animations on
[[ ! -f $animations_flag ]] || fail "animations on removes the no-animations flag"
HOME="$test_home" anarchy-toggle-animations
[[ -f $animations_flag ]] || fail "toggling animations flips the flag"
pass "animations toggle turns the no-animations flag the right way round"

# A session that renders on the CPU has animations off without the flag;
# turning them on there is remembered, and turning them off forgets it.
cpu_runtime="$TMPDIR/run"
mkdir -p "$cpu_runtime/hypr/cpu"
touch "$cpu_runtime/hypr/cpu/anarchy-software-rendering"
without_gpu="$test_home/.local/state/anarchy/toggles/animations-without-gpu"
cpu_session() {
  HOME="$test_home" XDG_RUNTIME_DIR="$cpu_runtime" HYPRLAND_INSTANCE_SIGNATURE=cpu "$@"
}
rm -f "$animations_flag"
cpu_session anarchy-hyprland-animations-off || fail "a CPU session counts animations as off without the flag"
cpu_session anarchy-toggle-animations
[[ -f $without_gpu && ! -f $animations_flag ]] || fail "turning animations on in a CPU session is remembered"
! cpu_session anarchy-hyprland-animations-off || fail "animations turned on in a CPU session count as on"
cpu_session anarchy-toggle-animations
[[ ! -f $without_gpu && -f $animations_flag ]] || fail "turning animations off again forgets the choice"
[[ $(cpu_session anarchy-toggle-blur status) == "off" ]] || fail "a CPU session counts blur as off without the flag"
cpu_session anarchy-toggle-blur
[[ $(cpu_session anarchy-toggle-blur status) == "on" && $(HOME="$test_home" anarchy-toggle-blur status) == "on" ]] || fail "blur turned on in a CPU session is remembered"
cpu_session anarchy-toggle-blur
[[ $(HOME="$test_home" anarchy-toggle-blur status) == "off" ]] || fail "turning blur off again holds everywhere"
rm -f "$animations_flag"
printf '#!/bin/bash\necho %s\n' "'{\"bool\": true}'" >"$stub_bin/hyprctl"
! cpu_session anarchy-hyprland-animations-off || fail "animations the user's looknfeel.lua kept on in a CPU session count as on"

# Argument-less toggle commands show usage on -h/--help and reject unsupported
# or trailing arguments before touching toggle flags, systemd, the shell, or
# notifications.
guard_home="$TMPDIR/guard-home"
guard_bin="$TMPDIR/guard-bin"
side_effects="$TMPDIR/guard-side-effects"
mkdir -p "$guard_home" "$guard_bin"
: >"$side_effects"

for helper in systemctl anarchy-shell anarchy-notification-send; do
  cat >"$guard_bin/$helper" <<'SH'
#!/bin/bash
printf '%s %s\n' "$(basename -- "$0")" "$*" >>"$GUARD_SIDE_EFFECTS"
SH
  chmod +x "$guard_bin/$helper"
done

assert_toggle_help() {
  local cmd=$1
  local expected_usage=$2
  local help_arg status

  for help_arg in -h --help; do
    status=0
    HOME="$guard_home" ANARCHY_SLEEP_CONFIG_DIR="$TMPDIR/no-sleep-config" \
      GUARD_SIDE_EFFECTS="$side_effects" PATH="$guard_bin:$ROOT/bin:$PATH" \
      "$ROOT/bin/$cmd" "$help_arg" >"$TMPDIR/out" 2>"$TMPDIR/err" || status=$?
    (( status == 0 )) || fail "$cmd $help_arg exits 0" "exit $status"
    [[ $(<"$TMPDIR/out") == "$expected_usage" ]] ||
      fail "$cmd $help_arg prints usage to stdout" "$(<"$TMPDIR/out")"
    [[ ! -s $TMPDIR/err ]] || fail "$cmd $help_arg writes nothing to stderr" "$(<"$TMPDIR/err")"
    [[ ! -e $guard_home/.local/state && ! -s $side_effects ]] ||
      fail "$cmd $help_arg leaves state unchanged"
  done
}

assert_toggle_rejected() {
  local cmd=$1
  local expected_usage=$2
  shift 2
  local status=0

  HOME="$guard_home" ANARCHY_SLEEP_CONFIG_DIR="$TMPDIR/no-sleep-config" \
    GUARD_SIDE_EFFECTS="$side_effects" PATH="$guard_bin:$ROOT/bin:$PATH" \
    "$ROOT/bin/$cmd" "$@" >"$TMPDIR/out" 2>"$TMPDIR/err" || status=$?
  (( status == 1 )) || fail "$cmd $* exits 1" "exit $status"
  [[ ! -s $TMPDIR/out ]] || fail "$cmd $* writes nothing to stdout" "$(<"$TMPDIR/out")"
  [[ $(<"$TMPDIR/err") == "$expected_usage" ]] ||
    fail "$cmd $* prints usage to stderr" "$(<"$TMPDIR/err")"
  [[ ! -e $guard_home/.local/state && ! -s $side_effects ]] ||
    fail "$cmd $* leaves state unchanged"
}

for cmd in \
  anarchy-toggle-crash-capture \
  anarchy-toggle-notification-silencing \
  anarchy-toggle-screensaver \
  anarchy-toggle-suspend \
  anarchy-toggle-theme-sync; do
  assert_toggle_help "$cmd" "Usage: $cmd"
  assert_toggle_rejected "$cmd" "Usage: $cmd" bogus
  assert_toggle_rejected "$cmd" "Usage: $cmd" --help bogus
done
pass "argument-less toggle commands handle help and reject bogus arguments without changing state"
printf '#!/bin/bash\nexit 0\n' >"$stub_bin/hyprctl"
pass "the animations toggle works in a session that renders on the CPU"
