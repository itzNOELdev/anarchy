#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# default/splash/stop leaves the splash up for an autologin to take down with
# --login, and takes it down itself on every other boot. It runs here against
# fixtures of /run and /etc, with a process named session standing in for the
# splash's, which it leaves without a session.pid once it has stopped it.

test_tmp=$(mktemp -d)
session_pid=""
trap '[[ -z $session_pid ]] || kill "$session_pid" 2>/dev/null || true; rm -rf "$test_tmp"' EXIT

pam=$ROOT/../images/system_files/shared/etc/pam.d
run=$test_tmp/run/reynard-splash
adopt=$test_tmp/run/reynard-splash-hold/adopt
mkdir -p "$test_tmp/bin"
cp "$(command -v sleep)" "$test_tmp/bin/session" 2>/dev/null
# Nothing of the machine's own is signalled.
printf '#!/bin/sh\nexit 1\n' >"$test_tmp/bin/pidof"
chmod +x "$test_tmp/bin/pidof"

sed -e "s|=/run/|=$test_tmp/run/|" -e "s|=/etc/|=$test_tmp/etc/|" \
  "$ROOT/default/splash/stop" >"$test_tmp/stop"
! grep -qE '=/(run|etc)/' "$test_tmp/stop" || fail "the stop's paths point at the fixtures"

# An autologin boot whose picture is held, as reynard-system-login writes it.
boot() {
  [[ -z $session_pid ]] || kill "$session_pid" 2>/dev/null || true
  rm -rf "$test_tmp/run" "$test_tmp/etc"
  mkdir -p "$run" "${adopt%/*}" "$test_tmp/etc/greetd" "$test_tmp/etc/pam.d"
  touch "$adopt"
  cp "$pam/greetd" "$pam/greetd-greeter" "$test_tmp/etc/pam.d/"
  printf '[initial_session]\nuser = "alice"\n' >"$test_tmp/etc/greetd/config.toml"
  # Gone on its own soon after, as the splash's session is once it is stopped.
  "$test_tmp/bin/session" 0.3 &
  session_pid=$!
  until [[ $(cat "/proc/$session_pid/comm" 2>/dev/null) == "session" ]]; do sleep 0.01; done
  echo "$session_pid" >"$run/session.pid"
}

stop() {
  PATH=$test_tmp/bin:$PATH sh "$test_tmp/stop" "$@"
}

is_up() {
  [[ -e $run/session.pid && ! -e $run/stopping ]]
}

boot
stop
is_up || fail "an autologin boot keeps the splash up until the login"
stop --login
is_up && fail "the login takes the splash down"
stop --login || fail "a later login finds nothing to stop"
pass "an autologin boot keeps the splash up until the login, which takes it down"

stops_early() {
  stop
  ! is_up || fail "$1"
}

boot; rm "$adopt"
stops_early "a splash whose picture isn't held is taken down before the login"
boot; sed -i '/initial_session/d' "$test_tmp/etc/greetd/config.toml"
stops_early "the splash is taken down before the login screen without autologin"
for service in greetd greetd-greeter; do
  boot; sed -i '/splash\/stop/d' "$test_tmp/etc/pam.d/$service"
  stops_early "the splash is taken down when $service can't"
  boot; sed -i '/splash\/stop/s/^/#/' "$test_tmp/etc/pam.d/$service"
  stops_early "the splash is taken down when $service has the stop commented out"
done
pass "every other boot takes the splash down before the login"

# pam_systemd's services come up before the splash goes.
awk '/^session.*include.*greetd/ { greetd = NR } /^session.*stop --login/ { stop = NR } END { exit !(greetd && stop > greetd) }' \
  "$pam/greetd" || fail "the login takes the splash down after pam_systemd"
pass "the login takes the splash down after pam_systemd"

# Only one it held: one it never did is still rolling for the stop service.
grep -q '^ExecStopPost=.*reynard-splash-hold/held .*/default/splash/stop --login' "$ROOT/etc/systemd/system/reynard-splash-hold.service" ||
  fail "the holder takes down a splash no login came for"
pass "the holder takes down a splash no login came for"
