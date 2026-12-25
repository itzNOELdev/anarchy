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
auth = s.index('sudo true')
assert auth < image, s
assert [l for l in s[:image] if l.startswith('sudo ') and l != 'sudo -n true'] == ['sudo true'], s
assert 'sudo -v' not in s, s
positions = [next(i for i, line in enumerate(s) if line.startswith(prefix)) for prefix in [
    'step:anarchy-update-image',
    'step:anarchy-update-flatpak',
    'step:anarchy-update-brew',
    'step:anarchy-update-mise',
    'step:anarchy-update-firmware',
    'step:anarchy-hook post-update',
    'step:anarchy-update-restart --services-only',
    'step:anarchy-update-stay-awake stop',
    'step:anarchy-update-restart --reboot-only',
]]
assert positions == sorted(positions), s
services = positions[6]
assert 'sudo -k' not in s, s
assert not any(line.startswith('sudo ') for line in s[services:]), s
assert not any(line.startswith('step:anarchy-notification-dismiss') for line in s), s
PY
  pass "update $args authorizes once up front and shares it across all steps"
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

# Lost sudo authorization (for example after an NTP clock step invalidates
# sudo's timestamp mid-update): the keepalive must notify instead of exiting
# silently, and the next privileged boundary must re-authenticate cleanly or
# skip the privileged step and fail cleanly.
notify_log="$boundary_tmp/notifications"
rm -f "$SUDO_TEST_ROOT/bin/anarchy-notification-send"
export SUDO_TEST_AUTH_TITLE
catalog="$ROOT/default/i18n/en/cli.json"
SUDO_TEST_AUTH_TITLE=$(jq -er '."update.authExpiredTitle"' "$catalog")
auth_warning=$(jq -er '."update.authExpired"' "$catalog")
auth_dismiss="step:anarchy-notification-dismiss $SUDO_TEST_AUTH_TITLE"
cat >"$SUDO_TEST_ROOT/bin/anarchy-notification-send" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >>"$notify_log"
STUB
chmod +x "$SUDO_TEST_ROOT/bin/anarchy-notification-send"

rm -f "$SUDO_TEST_ROOT/bin/anarchy-update-image"
cat >"$SUDO_TEST_ROOT/bin/anarchy-update-image" <<STUB
#!/bin/bash
set -euo pipefail
printf 'step:anarchy-update-image %s\n' "\$*" >>"\$SUDO_TEST_LOG"
sudo /usr/bin/true
if [[ \${SUDO_TEST_DROP_CACHE:-0} == "1" ]]; then
  /usr/bin/rm -f "\$SUDO_TEST_CACHE"
  if [[ \${SUDO_TEST_FAIL_REAUTH:-0} == "1" ]]; then
    : >"$boundary_tmp/fail-next-auth"
  fi
  if [[ \${SUDO_TEST_WAIT_NOTIFY:-0} == "1" ]]; then
    waited=0
    while ! grep -Fq -- "\$SUDO_TEST_AUTH_TITLE" "$notify_log" 2>/dev/null; do
      (( waited < 200 )) || {
        : >"$boundary_tmp/wait-notify-timeout"
        echo "timed out waiting for background keepalive notification" >&2
        exit 1
      }
      /usr/bin/sleep 0.05
      waited=\$((waited + 1))
    done
  fi
fi
STUB
chmod +x "$SUDO_TEST_ROOT/bin/anarchy-update-image"

rm -f "$SUDO_TEST_ROOT/bin/sudo"
cat >"$SUDO_TEST_ROOT/bin/sudo" <<STUB
#!/bin/bash
if [[ -e "$boundary_tmp/fail-next-auth" && \$* == "true" && ! -e \$SUDO_TEST_CACHE ]]; then
  printf 'sudo %s\n' "\$*" >>"\$SUDO_TEST_LOG"
  exit 1
fi
exec "$SUDO_TEST_ROOT/mock/sudo" "\$@"
STUB
chmod +x "$SUDO_TEST_ROOT/bin/sudo"

cat >"$SUDO_TEST_ROOT/bin/sleep" <<'STUB'
#!/bin/bash
exec /usr/bin/sleep 0.05
STUB
chmod +x "$SUDO_TEST_ROOT/bin/sleep"

# 1. Keepalive sees sudo -n true fail: notifies and foreground re-authenticates
# cleanly before firmware step.
reset_boundary
: >"$notify_log"
rm -f "$boundary_tmp/fail-next-auth" "$boundary_tmp/wait-notify-timeout"
SUDO_TEST_DROP_CACHE=1 SUDO_TEST_WAIT_NOTIFY=1 run_update -y || fail "update with recoverable keepalive loss failed" "$(<"$boundary_tmp/output")"
grep -Fq -- "$auth_warning" "$boundary_tmp/output" || fail "keepalive loss did not warn on stderr" "$(<"$boundary_tmp/output")"
grep -Fq -- "--sticky --transient $SUDO_TEST_AUTH_TITLE" "$notify_log" ||
  fail "keepalive loss did not send a transient password notification" "$(<"$notify_log")"
python3 - "$SUDO_TEST_LOG" "$auth_dismiss" <<'PY'
import sys
s = open(sys.argv[1]).read().splitlines()
image = s.index('step:anarchy-update-image ')
firmware = s.index('step:anarchy-update-firmware ')
between = s[image + 1:firmware]
assert 'sudo -n true' in between, between
assert 'sudo true' in between, between
assert sys.argv[2] in between, between
assert between.index('sudo true') < between.index(sys.argv[2]), between
PY
pass "keepalive loss notifies, re-authenticates before the next privileged step, and dismisses the sticky notification"

# 2. If re-authentication fails after keepalive loss, the privileged firmware
# step does not run without sudo, the alert is dismissed, stay-awake stops, and
# update exits non-zero.
reset_boundary
: >"$notify_log"
rm -f "$boundary_tmp/fail-next-auth" "$boundary_tmp/wait-notify-timeout"
if SUDO_TEST_DROP_CACHE=1 SUDO_TEST_WAIT_NOTIFY=1 SUDO_TEST_FAIL_REAUTH=1 run_update -y; then
  fail "update must fail when re-authentication fails after keepalive loss"
fi
[[ ! -e $boundary_tmp/wait-notify-timeout ]] ||
  fail "timed out waiting for background keepalive notification" "$(<"$boundary_tmp/output")"
grep -Fq -- "$SUDO_TEST_AUTH_TITLE" "$notify_log" || fail "failed re-auth did not send a desktop notification" "$(<"$notify_log")"
if grep -qE '^step:anarchy-update-firmware' "$SUDO_TEST_LOG"; then
  fail "failed re-auth still ran privileged firmware step" "$(<"$SUDO_TEST_LOG")"
fi
grep -Fxq -- "$auth_dismiss" "$SUDO_TEST_LOG" || fail "failed re-auth left the sticky notification" "$(<"$SUDO_TEST_LOG")"
grep -Fxq 'step:anarchy-update-stay-awake stop' "$SUDO_TEST_LOG" || fail "failed re-auth left the sleep inhibitor" "$(<"$SUDO_TEST_LOG")"
pass "failed re-authentication skips privileged steps cleanly, cleans up, and fails"

# 3. Expiration between keepalive ticks is caught before firmware and re-authenticated.
rm -f "$SUDO_TEST_ROOT/bin/sleep" "$boundary_tmp/fail-next-auth"
reset_boundary
: >"$notify_log"
SUDO_TEST_DROP_CACHE=1 run_update -y || fail "update with between-tick sudo loss failed" "$(<"$boundary_tmp/output")"
grep -Fq -- "$auth_warning" "$boundary_tmp/output" || fail "between-tick loss did not warn on stderr" "$(<"$boundary_tmp/output")"
grep -Fq -- "$SUDO_TEST_AUTH_TITLE" "$notify_log" || fail "between-tick loss did not send a desktop notification" "$(<"$notify_log")"
python3 - "$SUDO_TEST_LOG" "$auth_dismiss" <<'PY'
import sys
s = open(sys.argv[1]).read().splitlines()
image = s.index('step:anarchy-update-image ')
firmware = s.index('step:anarchy-update-firmware ')
between = s[image + 1:firmware]
assert 'sudo -n true' in between, between
assert 'sudo true' in between, between
assert sys.argv[2] in between, between
PY
pass "sudo expiration between keepalive ticks is caught, re-authenticated before firmware, and dismissed"
