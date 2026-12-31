#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"
source "$SHELL_TEST_DIR/fixtures/sudo-boundary-test.sh"
rm -f "$SUDO_TEST_ROOT/bin/reynard-update"
copy_boundary_file bin/reynard-update
export REYNARD_UPDATE_LOGGED=1

run_update() {
  "$SUDO_TEST_ROOT/bin/reynard-update" "$@" >"$boundary_tmp/output" 2>&1
}

for args in '-y' ''; do
  reset_boundary
  run_update $args || fail "update $args failed" "$(<"$boundary_tmp/output")"
  python3 - "$SUDO_TEST_LOG" <<'PY'
import sys
s = open(sys.argv[1]).read().splitlines()
image = s.index('step:reynard-update-image ')
# Only the image step, a stand-in here, may use sudo: anything else would ask.
assert [i for i, l in enumerate(s) if l.startswith('sudo ')] == [image + 1], s
assert not any('firmware' in line for line in s), s
positions = [next(i for i, line in enumerate(s) if line.startswith(prefix)) for prefix in [
    'step:reynard-update-image',
    'step:reynard-update-flatpak',
    'step:reynard-update-brew',
    'step:reynard-update-mise',
    'step:reynard-update-containers',
    'step:reynard-hook post-update',
    'step:reynard-update-restart --services-only',
    'step:reynard-update-stay-awake stop',
    'step:reynard-update-restart --reboot-only',
]]
assert positions == sorted(positions), s
PY
  pass "update $args uses sudo for nothing but the image, and leaves firmware alone"
done

for step in reynard-update-image reynard-hook; do
  reset_boundary
  export SUDO_TEST_FAIL_STEP=$step
  if run_update -y; then fail "$step failure must fail the update"; fi
  grep -Fxq 'step:reynard-update-stay-awake stop' "$SUDO_TEST_LOG" || fail "failed $step left the sleep inhibitor" "$(<"$SUDO_TEST_LOG")"
  pass "update stops non-zero after $step fails and releases the sleep inhibitor"
done

reset_boundary
export SUDO_TEST_SIGNAL_STEP=reynard-hook
if run_update -y; then fail "interrupted update must fail"; fi
grep -Fxq 'step:reynard-update-stay-awake stop' "$SUDO_TEST_LOG" || fail "an interrupted update left the sleep inhibitor" "$(<"$SUDO_TEST_LOG")"
pass "update stops on TERM and releases the sleep inhibitor"

hooks="$SUDO_TEST_HOME/.config/reynard/hooks/post-update.d"
mkdir -p "$hooks"
printf '# sudo is not needed here\ntrue\n' >"$hooks/plain"
printf 'sudo true\n' >"$hooks/off.sample"
reset_boundary
run_update -y || fail "update with plain hooks failed" "$(<"$boundary_tmp/output")"
! grep -Fxq 'sudo true' "$SUDO_TEST_LOG" || fail "hooks without sudo need no password" "$(<"$SUDO_TEST_LOG")"

printf 'sudo systemctl restart example\n' >"$hooks/restart"
reset_boundary
run_update -y || fail "update with a sudo hook failed" "$(<"$boundary_tmp/output")"
grep -Fxq 'sudo true' "$SUDO_TEST_LOG" && (( $(grep -nFx -m1 'sudo true' "$SUDO_TEST_LOG" | cut -d: -f1) < $(grep -n -m1 '^step:reynard-update-image' "$SUDO_TEST_LOG" | cut -d: -f1) )) ||
  fail "a hook that uses sudo is authorized before the downloads" "$(<"$SUDO_TEST_LOG")"
pass "update asks for a password up front only when a post-update hook uses sudo"
