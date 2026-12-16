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
mkdir -p "$dest/.git" "$dest/bin" "$dest/default" "$dest/shell"'
write_stub anarchy-dev-link 'printf "link\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-dev-unlink 'printf "unlink\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-state 'printf "state\t%s\n" "$*" >>"$LOG_FILE"'
write_stub anarchy-update-restart 'printf "restart\t%s\n" "$*" >>"$LOG_FILE"'

run_channel() {
  HOME="$test_tmp/home" \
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
grep -q '^link	.* --no-reboot$' "$log_file" || fail "dev channel links ~/anarchy" "$(cat "$log_file")"
grep -q '^state	set reboot-required$' "$log_file" || fail "dev channel sets reboot-required"
grep -q '^restart	--reboot-only$' "$log_file" || fail "dev channel offers reboot"
pass "switching to dev clones and links ~/anarchy"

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
