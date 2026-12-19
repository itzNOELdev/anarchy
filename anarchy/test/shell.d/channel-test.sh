#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

stub_bin="$test_tmp/bin"
log_file="$test_tmp/channel.log"
channel_file="$test_tmp/channel"
mkdir -p "$stub_bin" "$test_tmp/home"

write_stub() {
  local name="$1"
  local body="$2"
  cat >"$stub_bin/$name" <<<"#!/bin/bash
$body"
  chmod +x "$stub_bin/$name"
}

write_stub sudo 'printf "sudo\t%s\n" "$*" >>"$LOG_FILE"
if [[ $1 == "install" ]]; then cat >"${@: -1}"; fi'
write_stub gum 'printf "gum\n" >>"$LOG_FILE"; exit 0'
write_stub git 'printf "git\t%s\n" "$*" >>"$LOG_FILE"
dest="${@: -1}"
mkdir -p "$dest/.git" "$dest/anarchy/bin" "$dest/anarchy/default" "$dest/anarchy/shell"'
write_stub anarchy-dev-link 'printf "link\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-dev-unlink 'printf "unlink\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-state 'printf "state\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-update-restart 'printf "restart\t%s\n" "$*" >>"$LOG_FILE"'

run_channel() {
  HOME="${TEST_HOME:-$test_tmp/home}" \
    ANARCHY_PATH="${TEST_ANARCHY_PATH:-/usr/share/anarchy}" \
    ANARCHY_CHANNEL_FILE="$channel_file" \
    LOG_FILE="$log_file" \
    PATH="$stub_bin:$ROOT/bin:$PATH" \
    "$ROOT/bin/anarchy-channel-set" "$@"
}

[[ $(ANARCHY_PATH=/usr/share/anarchy ANARCHY_CHANNEL_FILE="$channel_file" "$ROOT/bin/anarchy-channel-current") == "stable" ]] ||
  fail "channel-current defaults to stable"
[[ $(ANARCHY_PATH="$test_tmp/home/anarchy" ANARCHY_CHANNEL_FILE="$channel_file" "$ROOT/bin/anarchy-channel-current") == "dev" ]] ||
  fail "channel-current reports dev when ANARCHY_PATH overrides the system tree"
pass "channel-current distinguishes stable and dev"

: >"$log_file"
run_channel dev
expected_source="$test_tmp/home/anarchy/anarchy"
grep -qF "link	$expected_source --no-reboot" "$log_file" ||
  fail "dev channel links the nested desktop source tree" "$(cat "$log_file")"
grep -q '^state	set reboot-required$' "$log_file" || fail "dev channel sets reboot-required"
grep -q '^restart	--reboot-only$' "$log_file" || fail "dev channel offers reboot"
pass "switching to dev clones the monorepo and links its desktop source tree"

legacy_home="$test_tmp/legacy-home"
mkdir -p "$legacy_home/anarchy/.git" "$legacy_home/anarchy/bin" "$legacy_home/anarchy/default" "$legacy_home/anarchy/shell"
: >"$log_file"
if TEST_HOME="$legacy_home" run_channel dev >"$test_tmp/legacy.out" 2>&1; then
  fail "dev channel rejects a flat legacy checkout"
fi
grep -qF "expected the desktop source tree at $legacy_home/anarchy/anarchy" "$test_tmp/legacy.out" ||
  fail "dev channel explains the required monorepo source path" "$(cat "$test_tmp/legacy.out")"
! grep -q $'^link\t' "$log_file" || fail "dev channel does not link a legacy checkout" "$(cat "$log_file")"
pass "dev channel clearly rejects a flat legacy checkout"

: >"$log_file"
TEST_ANARCHY_PATH="$test_tmp/home/anarchy" run_channel stable
grep -q '^unlink	--no-reboot$' "$log_file" || fail "stable channel unlinks dev checkout" "$(cat "$log_file")"
[[ $(<"$channel_file") == "stable" ]] || fail "stable channel writes channel state"
pass "switching back to stable unlinks the dev checkout"

if run_channel rc >/dev/null 2>&1; then
  fail "the retired rc channel should be rejected"
fi
pass "retired channels are rejected"

assert_usage_rejected() {
  local description="$1"
  shift

  : >"$log_file"
  if run_channel "$@" >"$test_tmp/usage.out" 2>&1; then
    fail "$description"
  fi
  [[ $(<"$test_tmp/usage.out") == "Usage: anarchy-channel-set <stable|dev>" ]] ||
    fail "$description (usage output)" "$(cat "$test_tmp/usage.out")"
  if [[ -s $log_file ]]; then
    fail "$description (invoked helpers)" "$(cat "$log_file")"
  fi
  pass "$description"
}

assert_usage_rejected "missing channel argument exits non-zero, prints usage, and invokes no helpers"
assert_usage_rejected "extra channel arguments exit non-zero, print usage, and invoke no helpers" stable extra
