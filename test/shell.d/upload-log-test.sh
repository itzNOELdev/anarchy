#!/bin/bash
set -euo pipefail

# shellcheck source=base-test.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

SCRIPT="$ROOT/bin/anarchy-upload-log"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

# Minimal PATH containing standard utilities + curl stub, deliberately omitting
# anarchy-cmd-present (matches anarchy-settings installed without anarchy).
for cmd in bash cat cmp date mktemp rm stat uname; do
  ln -s "$(command -v "$cmd")" "$work/bin/$cmd"
done
cat >"$work/bin/curl" <<'STUB'
#!/bin/bash
echo "https://logs.omarchy.org/test-id"
STUB
cat >"$work/bin/journalctl" <<'STUB'
#!/bin/bash
echo "sample boot log line"
STUB
chmod +x "$work/bin/curl" "$work/bin/journalctl"

# 1. Without fastfetch and without anarchy-cmd-present: must not emit command-not-found.
err="$work/stderr-nofastfetch"
out=$(PATH="$work/bin" "$SCRIPT" this-boot 2>"$err")
[[ ! -s $err ]] || fail "anarchy-upload-log runs without stderr when fastfetch is absent" "$(cat "$err")"
[[ $out == *"https://logs.omarchy.org/test-id"* ]] || fail "anarchy-upload-log uploads without fastfetch" "$out"
pass "anarchy-upload-log succeeds without anarchy-cmd-present or fastfetch"

# 2. With fastfetch present and anarchy-cmd-present absent: must invoke fastfetch.
cat >"$work/bin/fastfetch" <<'STUB'
#!/bin/bash
echo "FASTFETCH_CALLED" >"$WORK_DIR/fastfetch.ran"
echo "OS: Anarchy"
STUB
chmod +x "$work/bin/fastfetch"
err="$work/stderr-fastfetch"
out=$(WORK_DIR="$work" PATH="$work/bin" "$SCRIPT" this-boot 2>"$err")
[[ ! -s $err ]] || fail "anarchy-upload-log runs without stderr when fastfetch is present" "$(cat "$err")"
[[ -f $work/fastfetch.ran ]] || fail "fastfetch was invoked when present on PATH"
[[ $out == *"https://logs.omarchy.org/test-id"* ]] || fail "anarchy-upload-log uploads with fastfetch" "$out"
pass "anarchy-upload-log uses fastfetch when available without anarchy-cmd-present"
