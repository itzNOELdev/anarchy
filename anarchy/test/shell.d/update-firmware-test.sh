#!/bin/bash

set -euo pipefail

# shellcheck source=base-test.sh
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

if (( EUID == 0 )); then
  skip "running as root, where anarchy-update-firmware calls no sudo"
  exit 0
fi

script="$ROOT/bin/anarchy-update-firmware"
test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
mkdir -p "$stub_bin"

cat >"$stub_bin/anarchy-cmd-missing" <<'SH'
#!/bin/bash
[[ ${TEST_FWUPDMGR_MISSING:-0} == "1" ]]
SH

cat >"$stub_bin/fwupdmgr" <<'SH'
#!/bin/bash
printf 'fwupdmgr %s\n' "$*" >>"$TEST_LOG"
case $1 in
  refresh) exit "${TEST_REFRESH_STATUS:-0}" ;;
  update) exit "${TEST_UPDATE_STATUS:-0}" ;;
esac
SH

cat >"$stub_bin/sudo" <<'SH'
#!/bin/bash
printf 'sudo %s\n' "$*" >>"$TEST_LOG"
exec "$@"
SH

chmod +x "$stub_bin/"*

run_fw() {
  : >"$test_tmp/log"
  env TEST_LOG="$test_tmp/log" PATH="$stub_bin:$ROOT/bin:$PATH" "$@" "$script" \
    >"$test_tmp/out" 2>"$test_tmp/err"
}

if run_fw TEST_FWUPDMGR_MISSING=1; then
  fail "missing fwupdmgr must fail"
fi
pass "a missing fwupdmgr fails"

# fwupdmgr exits 2 when there is nothing to do.
run_fw TEST_REFRESH_STATUS=2 TEST_UPDATE_STATUS=2 || fail "nothing to update exits 0" "$(cat "$test_tmp/err")"
grep -Fxq 'fwupdmgr update' "$test_tmp/log" || fail "current metadata still updates" "$(cat "$test_tmp/log")"
pass "current metadata and firmware count as success"

if run_fw TEST_REFRESH_STATUS=1; then
  fail "a failed refresh must fail"
fi
if grep -Fxq 'fwupdmgr update' "$test_tmp/log"; then
  fail "a failed refresh must not update" "$(cat "$test_tmp/log")"
fi
if run_fw TEST_UPDATE_STATUS=1; then
  fail "a failed update must fail"
fi
pass "a failed refresh or update fails"
