#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT
mkdir -p "$TMPDIR/home" "$TMPDIR/bin"
calls="$TMPDIR/calls"

cat >"$TMPDIR/bin/anarchy-shell" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$ANARCHY_TEST_CALLS"
printf 'ok\n'
SH
chmod +x "$TMPDIR/bin/anarchy-shell"

run_enable() {
  HOME="$TMPDIR/home" \
    ANARCHY_PATH="$ROOT" \
    ANARCHY_TEST_CALLS="$calls" \
    PATH="$TMPDIR/bin:$ROOT/bin:$PATH" \
    anarchy-plugin-enable "$@"
}

run_enable anarchy.active-window --section right >/dev/null
grep -Fqx 'shell enablePlugin anarchy.active-window {"section":"right"}' "$calls" ||
  fail "plugin enable did not combine activation and placement"
pass "plugin enable combines activation and placement in one shell mutation"

run_enable anarchy.clock --before anarchy.weather >/dev/null
grep -Fqx 'shell enablePlugin anarchy.clock {"before":"anarchy.weather"}' "$calls" ||
  fail "plugin enable did not preserve relative placement"
pass "plugin enable forwards relative placement"

run_enable anarchy.dropbox >/dev/null
grep -Fqx 'shell enablePlugin anarchy.dropbox {}' "$calls" ||
  fail "plugin enable did not use manifest-default placement"
pass "plugin enable leaves default placement to the registry"

if run_enable anarchy.bar --section right >/dev/null 2>&1; then
  fail "plugin enable accepted placement for a full bar"
fi
pass "plugin enable rejects placement for full bars"
