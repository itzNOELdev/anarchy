#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
mkdir -p "$mock_bin" "$test_home/.ssh"
export HOME="$test_home" XDG_CONFIG_HOME="$test_home/.config" ANARCHY_PATH="$ROOT"
export WAYLAND_DISPLAY=wayland-1
export LOG="$test_tmp/log"
export PATH="$mock_bin:$ROOT/bin:$PATH"

cat >"$mock_bin/anarchy-i18n" <<'SH'
#!/bin/bash
printf '%s\n' "$1"
SH

cat >"$mock_bin/gum" <<'SH'
#!/bin/bash
if [[ $* == *--password* ]]; then
  printf '%s\n' "${TEST_TOKEN:-ghp_fake}"
elif [[ $* == *you@example.com* ]]; then
  printf '%s\n' 'jane@example.com'
elif [[ $1 == confirm ]]; then
  exit 0
else
  printf '%s\n' 'Jane Doe'
fi
SH

cat >"$mock_bin/git" <<'SH'
#!/bin/bash
printf 'git:%s\n' "$*" >>"$LOG"
SH

cat >"$mock_bin/anarchy-restart-xcompose" <<'SH'
#!/bin/bash
exit 0
SH

cat >"$mock_bin/anarchy-cmd-present" <<'SH'
#!/bin/bash
[[ $1 == gh && ${GH_PRESENT:-1} == 1 ]]
SH

cat >"$mock_bin/anarchy-cmd-missing" <<'SH'
#!/bin/bash
[[ $1 == gh && ${GH_PRESENT:-1} == 0 ]]
SH

cat >"$mock_bin/anarchy-software" <<'SH'
#!/bin/bash
printf 'software:%s\n' "$*" >>"$LOG"
exit "${SOFTWARE_INSTALL_STATUS:-0}"
SH

cat >"$mock_bin/gh" <<'SH'
#!/bin/bash
if [[ $* == "auth status --hostname github.com" ]]; then
  exit "${GH_AUTH_STATUS:-1}"
elif [[ $* == "auth login"* ]]; then
  printf 'gh:%s\n' "$*" >>"$LOG"
  exit "${GH_LOGIN_STATUS:-0}"
fi
printf 'gh:%s\n' "$*" >>"$LOG"
SH

cat >"$mock_bin/anarchy-cmd-default-browser" <<'SH'
#!/bin/bash
printf 'browser-check\n' >>"$LOG"
exit "${BROWSER_STATUS:-0}"
SH

cat >"$mock_bin/anarchy-launch-browser" <<'SH'
#!/bin/bash
printf 'browser:%s\n' "$*" >>"$LOG"
exit "${BROWSER_FAIL:-0}"
SH

cat >"$mock_bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf 'notification:%s\n' "$*" >>"$LOG"
SH

cat >"$mock_bin/anarchy-security-ssh-key" <<'SH'
#!/bin/bash
printf 'ssh-ed25519 AAAAtestkey laptop\n'
SH

cat >"$mock_bin/wl-copy" <<'SH'
#!/bin/bash
cat >/dev/null
printf 'clipboard\n' >>"$LOG"
SH

cat >"$mock_bin/ssh-keygen" <<'SH'
#!/bin/bash
printf '256 SHA256:ABC laptop (ED25519)\n'
SH

chmod +x "$mock_bin"/*

setup_git() {
  : >"$LOG"
  HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" "$ROOT/bin/anarchy-setup-git" "$@"
}

# The token URL is shown even when the browser launcher fails, and a failed
# browser never raises the launcher's critical notification in this flow.
BROWSER_STATUS=0 BROWSER_FAIL=1 setup_git >"$test_tmp/out" 2>"$test_tmp/err"
grep -Fq 'https://github.com/settings/tokens/new?' "$test_tmp/out" ||
  fail "setup git always shows the token URL" "$(cat "$test_tmp/out")"
grep -Fq 'browser:https://github.com/settings/tokens/new?' "$LOG" ||
  fail "setup git tries a configured browser" "$(cat "$LOG")"
! grep -Fq 'notification:' "$LOG" ||
  fail "a best-effort browser open must not raise a critical notification" "$(cat "$LOG")"
pass "setup git shows the token URL even when the browser fails"

# Without a default browser, skip the launcher entirely and still show the URL.
BROWSER_STATUS=1 setup_git >"$test_tmp/out" 2>"$test_tmp/err"
grep -Fq 'https://github.com/settings/tokens/new?' "$test_tmp/out" ||
  fail "headless setup git still shows the token URL" "$(cat "$test_tmp/out")"
! grep -Fq 'browser:' "$LOG" || fail "headless setup git must not launch a browser" "$(cat "$LOG")"
pass "setup git leaves the URL visible without a browser"

# An unavailable gh must name the prerequisite instead of failing silently.
GH_PRESENT=0 SOFTWARE_INSTALL_STATUS=1 setup_git >"$test_tmp/out" 2>"$test_tmp/err" &&
  fail "setup git must fail when gh cannot be installed"
grep -Fq 'brew-install' "$test_tmp/err" ||
  fail "a failed gh install must explain the Homebrew prerequisite" "$(cat "$test_tmp/err")"
pass "setup git explains a failed gh install"

GH_LOGIN_STATUS=1 setup_git >"$test_tmp/out" 2>"$test_tmp/err" &&
  fail "setup git must fail when GitHub rejects the token"
grep -Fq 'did not accept that token' "$test_tmp/err" ||
  fail "a rejected token must say what to do next" "$(cat "$test_tmp/err")"
pass "setup git explains a rejected token"

# The SSH flows show their URLs too, with the browser open as a bonus only.
BROWSER_STATUS=0 BROWSER_FAIL=1 HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" \
  "$ROOT/bin/anarchy-security-ssh-publish" >"$test_tmp/out" 2>"$test_tmp/err"
grep -Fq 'https://github.com/settings/ssh/new' "$test_tmp/out" ||
  fail "SSH publish always shows its URL" "$(cat "$test_tmp/out")"
grep -Fq 'clipboard' "$LOG" || fail "SSH publish still copies the key" "$(cat "$LOG")"
! grep -Fq 'notification:' "$LOG" ||
  fail "SSH publish must not raise a critical notification" "$(cat "$LOG")"
pass "SSH publish keeps its URL visible when the browser fails"

printf 'ssh-ed25519 AAAAtestkey laptop\n' >"$test_home/.ssh/id_tpm.pub"
: >"$LOG"
BROWSER_STATUS=1 HOME="$test_home" PATH="$mock_bin:$ROOT/bin:$PATH" \
  "$ROOT/bin/anarchy-security-ssh-revoke" >"$test_tmp/out" 2>"$test_tmp/err"
grep -Fq 'https://github.com/settings/keys' "$test_tmp/out" ||
  fail "SSH revoke always shows its URL" "$(cat "$test_tmp/out")"
! grep -Fq 'browser:' "$LOG" || fail "headless SSH revoke must not launch a browser" "$(cat "$LOG")"
pass "SSH revoke keeps its URL visible without a browser"
