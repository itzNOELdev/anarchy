#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# anarchy-system-login writes greetd's configuration: the user the login screen
# signs in and whether autologin starts their session.

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

tree="$test_tmp/root"
config="$tree/etc/greetd/config.toml"
splash=/usr/share/anarchy/default/splash

new_tree() {
  rm -rf "$tree"
  mkdir -p "$tree/etc"
  printf 'root:x:0:0::/root:/bin/bash\nalice:x:1000:1000::/home/alice:/bin/bash\n' >"$tree/etc/passwd"
}

login() {
  "$ROOT/bin/anarchy-system-login" --root "$tree" "$@"
}

# The user the login screen names and the one autologin starts, "-" for none.
greeter_user() {
  sed -n "s|^command = \"$splash/greeter *\\(.*\\)\"\$|\\1|p" "$config"
}
autologin_user() {
  sed -n '/^\[initial_session\]/,$ s/^user = "\(.*\)"$/\1/p' "$config"
}

assert_login() {
  local description=$1 greeter=$2 autologin=$3
  [[ $(greeter_user) == "$greeter" && $(autologin_user) == "$autologin" ]] ||
    fail "$description" "$(cat "$config")"
  pass "$description"
}

new_tree
login alice --autologin
assert_login "a user with autologin gets the login screen and the initial session" alice alice
[[ $(sed -n '/^\[initial_session\]/,$ s/^command = //p' "$config") == "\"$splash/login-session --passwordless\"" ]] ||
  fail "autologin starts the Anarchy session with the passwordless keyring" "$(cat "$config")"
pass "autologin starts the Anarchy session with the passwordless keyring"
grep -Fxq 'user = "greetd"' "$config" || fail "the login screen runs as Fedora's greetd account" "$(cat "$config")"
pass "the login screen runs as Fedora's greetd account"
[[ $(sed -n '/^\[terminal\]/,/^\[/ s/^text_mode = //p' "$config") == "false" ]] ||
  fail "greetd leaves the console in the boot splash's graphics mode" "$(cat "$config")"
pass "greetd leaves the console in the boot splash's graphics mode"
[[ $(sed -n '/^\[terminal\]/,/^\[/ s/^switch = //p' "$config") == "false" ]] ||
  fail "the login screen never takes the display from somebody at another console" "$(cat "$config")"
pass "the login screen never takes the display from somebody at another console"

# Settings asks whether the account it runs as is signed in by itself.
autologin_active() {
  ANARCHY_GREETD_CONFIG="$config" "$ROOT/bin/anarchy-security-autologin" --active
}
if autologin_active; then fail "someone else's autologin isn't this account's"; fi
sed -i "s/^user = \"alice\"$/user = \"$(id -un)\"/" "$config"
autologin_active || fail "this account's autologin reads as on" "$(cat "$config")"
pass "autologin reads as on for the account it signs in alone"

login alice --autologin
login --no-autologin
assert_login "--no-autologin keeps the user and drops the initial session" alice ""
if autologin_active; then fail "autologin reads as off once it is dropped"; fi
pass "autologin reads as off once it is dropped"

login alice
assert_login "a user alone gets no autologin" alice ""

if login bob 2>/dev/null; then
  fail "an account that does not exist is refused"
fi
assert_login "a refused user leaves the configuration as it was" alice ""

new_tree
login alice --autologin
login --reset
assert_login "--reset forgets the user and the autologin" "" ""
