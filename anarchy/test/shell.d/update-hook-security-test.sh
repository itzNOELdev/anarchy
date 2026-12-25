#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"
source "$SHELL_TEST_DIR/fixtures/sudo-boundary-test.sh"
rm -f "$SUDO_TEST_ROOT/bin/anarchy-update"
copy_boundary_file bin/anarchy-update
export ANARCHY_UPDATE_LOGGED=1

run_update() {
  "$SUDO_TEST_ROOT/bin/anarchy-update" "$@" >"$boundary_tmp/output" 2>&1
}

for args in '-y' ''; do
  reset_boundary
  run_update $args || fail "update $args failed" "$(<"$boundary_tmp/output")"
  python3 - "$SUDO_TEST_LOG" <<'PY'
import sys
s = open(sys.argv[1]).read().splitlines()
image = s.index('step:anarchy-update-image ')
# Only the image step, a stand-in here, may use sudo: anything else would ask.
assert [i for i, l in enumerate(s) if l.startswith('sudo ')] == [image + 1], s
assert not any('firmware' in line for line in s), s
positions = [next(i for i, line in enumerate(s) if line.startswith(prefix)) for prefix in [
    'step:anarchy-update-image',
    'step:anarchy-update-flatpak',
    'step:anarchy-update-brew',
    'step:anarchy-update-mise',
    'step:anarchy-hook post-update',
    'step:anarchy-update-restart --services-only',
    'step:anarchy-update-stay-awake stop',
    'step:anarchy-update-restart --reboot-only',
]]
assert positions == sorted(positions), s
PY
  pass "update $args uses sudo for nothing but the image, and leaves firmware alone"
done

for step in anarchy-update-image anarchy-hook; do
  reset_boundary
  export SUDO_TEST_FAIL_STEP=$step
  if run_update -y; then fail "$step failure must fail the update"; fi
  grep -Fxq 'step:anarchy-update-stay-awake stop' "$SUDO_TEST_LOG" || fail "failed $step left the sleep inhibitor" "$(<"$SUDO_TEST_LOG")"
  pass "update stops non-zero after $step fails and releases the sleep inhibitor"
done

reset_boundary
export SUDO_TEST_SIGNAL_STEP=anarchy-hook
if run_update -y; then fail "interrupted update must fail"; fi
grep -Fxq 'step:anarchy-update-stay-awake stop' "$SUDO_TEST_LOG" || fail "an interrupted update left the sleep inhibitor" "$(<"$SUDO_TEST_LOG")"
pass "update stops on TERM and releases the sleep inhibitor"
