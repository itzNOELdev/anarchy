#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# The splash holder keeps its DRM files open (and the adopt file present)
# from the splash's stop until a desktop session takes the displays, so
# the login screen's exit does not put the blank console back in between.
# Fixtures stand in for /proc (logind's open files), /dev/dri, and logind's
# session list; a mutator moves the scenario through its phases.

hold_script="$ROOT/default/splash/hold"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

# Runner: sources the holder and waits, with fixture paths from $FIXDIR.
cat >"$test_tmp/runner.sh" <<'SH'
#!/bin/bash
source "$HOLD_SCRIPT"
proc="$FIXDIR/proc"
dri="$FIXDIR/dri"
drm="$FIXDIR/drm"
nodes=("$FIXDIR/dri/card0" "$FIXDIR/dri/card1")
find_logind() { cat "$FIXDIR/logind.pid" 2>/dev/null || true; }
adopt="$FIXDIR/run/adopt"
cap=${CAP:-4}
session_classes() { cat "$FIXDIR/sessions"; }
mkfifo "$FIXDIR/events.fifo"
exec {events}<>"$FIXDIR/events.fifo"
touch "$adopt"
wait_for_session
SH

setup_fixture() {
  fixdir="$test_tmp/$1"
  mkdir -p "$fixdir/proc/4242/fd" "$fixdir/dri" "$fixdir/run" "$fixdir/drm"
  touch "$fixdir/dri/card0" "$fixdir/dri/card1" "$fixdir/sessions"
  echo 4242 >"$fixdir/logind.pid"
}

logind_holds() {
  ln -sf "$fixdir/dri/card0" "$fixdir/proc/4242/fd/3"
  ln -sf "$fixdir/dri/card1" "$fixdir/proc/4242/fd/4"
}

logind_releases() {
  rm -f "$fixdir/proc/4242/fd/3" "$fixdir/proc/4242/fd/4"
}

run_holder() {
  timeout 40 env HOLD_SCRIPT="$hold_script" FIXDIR="$fixdir" CAP="${2:-4}" bash "$test_tmp/runner.sh"
}

# Scenario 1: greeter takes the displays, then a desktop session does.
setup_fixture greeter-then-desktop
(
  sleep 1
  printf 'c1 greeter tty\n9 user tty\n' >"$fixdir/sessions"
  logind_holds
  sleep 4
  printf '2 user wayland\n9 user tty\n' >"$fixdir/sessions"
) &
mutator=$!
run_holder desktop 4 >"$test_tmp/desktop.log" 2>&1 &
holder_pid=$!
sleep 3
[[ -e $fixdir/run/adopt ]] ||
  fail "adopt file survives while the greeter holds the displays" "$(cat "$test_tmp/desktop.log")"
wait "$holder_pid" || fail "holder exits when the desktop session takes over" "$(cat "$test_tmp/desktop.log")"
wait "$mutator" 2>/dev/null || true
[[ ! -e $fixdir/run/adopt ]] ||
  fail "adopt file removed once the desktop session takes over" "$(cat "$test_tmp/desktop.log")"
grep -q "letting go: a desktop session has every display" "$test_tmp/desktop.log" ||
  fail "holder reports the desktop takeover" "$(cat "$test_tmp/desktop.log")"
pass "holder keeps holding and keeps adopt across the greeter until the desktop takes over"

# Scenario 2: greeter takes the displays, then goes away with no desktop.
setup_fixture greeter-then-nothing
(
  sleep 1
  printf 'c1 greeter tty\n9 user tty\n' >"$fixdir/sessions"
  logind_holds
  sleep 3
  : >"$fixdir/sessions"
  logind_releases
) &
mutator=$!
run_holder nothing 4 >"$test_tmp/nothing.log" 2>&1 || fail "holder exits after the grace period" "$(cat "$test_tmp/nothing.log")"
wait "$mutator" 2>/dev/null || true
[[ ! -e $fixdir/run/adopt ]] ||
  fail "adopt file removed when the grace period expires" "$(cat "$test_tmp/nothing.log")"
grep -q "letting go: no desktop session took" "$test_tmp/nothing.log" ||
  fail "holder reports the grace expiry" "$(cat "$test_tmp/nothing.log")"
pass "holder lets go after the grace period when no desktop follows the greeter"

# Scenario 3: no session ever takes the displays.
setup_fixture never-taken
run_holder never 3 >"$test_tmp/never.log" 2>&1 || fail "holder exits at the cap when nothing takes over" "$(cat "$test_tmp/never.log")"
[[ ! -e $fixdir/run/adopt ]] ||
  fail "adopt file removed when nothing ever took over" "$(cat "$test_tmp/never.log")"
grep -q "letting go: no desktop session took" "$test_tmp/never.log" ||
  fail "holder reports the cap expiry" "$(cat "$test_tmp/never.log")"
pass "holder lets go at the cap when no session takes the displays"

# Scenario 4: logind itself starts late; the holder must not give up early.
setup_fixture late-logind
rm -f "$fixdir/logind.pid"
(
  sleep 3
  echo 4242 >"$fixdir/logind.pid"
  printf 'c1 greeter tty\n9 user tty\n' >"$fixdir/sessions"
  logind_holds
  sleep 3
  printf '2 user wayland\n9 user tty\n' >"$fixdir/sessions"
) &
mutator=$!
run_holder late 6 >"$test_tmp/late.log" 2>&1 &
holder_pid=$!
sleep 4
kill -0 "$holder_pid" 2>/dev/null ||
  fail "holder still waiting when logind appears late" "$(cat "$test_tmp/late.log")"
wait "$holder_pid" || fail "holder exits when the desktop takes over after a late logind" "$(cat "$test_tmp/late.log")"
wait "$mutator" 2>/dev/null || true
grep -q "letting go: a desktop session has every display" "$test_tmp/late.log" ||
  fail "holder reports the desktop takeover after a late logind" "$(cat "$test_tmp/late.log")"
pass "holder waits for a late logind instead of silently letting go"
