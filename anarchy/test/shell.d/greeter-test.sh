#!/bin/bash

# The login screen, in the hidden compositor: greetd (a stand-in that knows one
# password) gets the password whatever was done to the power button first, and
# the power button asks for what was picked.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "login screen test"

if ! command -v wtype >/dev/null 2>&1; then
  skip "login screen test needs wtype"
  exit 0
fi

test_tmp=$(mktemp -d)
greetd="" greeter=""
trap 'kill $greetd $greeter 2>/dev/null || true; rm -rf "$test_tmp"' EXIT

mkdir "$test_tmp/bin"
cat >"$test_tmp/bin/systemctl" <<SH
#!/bin/bash
echo "systemctl \$*" >>"$test_tmp/log"
[[ \$1 != "poweroff" ]]
SH
chmod +x "$test_tmp/bin/systemctl"
touch "$test_tmp/log"

python3 "$SHELL_TEST_DIR/fixtures/greeter/greetd.py" "$test_tmp/greetd.sock" "$test_tmp/log" &
greetd=$!
for (( i = 0; i < 100; i++ )); do
  [[ -S $test_tmp/greetd.sock ]] && break
  sleep 0.05
done

PATH=$test_tmp/bin:$PATH GREETD_SOCK=$test_tmp/greetd.sock ANARCHY_GREETER_USER=alice \
  quickshell -n -p "$ROOT/default/splash/ui/greeter.qml" >"$test_tmp/greeter.log" 2>&1 &
greeter=$!

shown() {
  hyprctl layers -j | jq -e '[.. | .namespace? // empty] | index("anarchy-splash")' >/dev/null
}
for (( i = 0; i < 100; i++ )); do
  shown && break
  sleep 0.05
done
shown || fail "the login screen opens" "$(cat "$test_tmp/greeter.log")"
sleep 0.5

logged() {
  local i
  for (( i = 0; i < 60; i++ )); do
    [[ $(<"$test_tmp/log") == "$1" ]] && return
    sleep 0.05
  done
  fail "$2" "$(cat "$test_tmp/log" "$test_tmp/greeter.log")"
}

wtype -s 100 -k Down -s 60 -k Down -s 60 -k Down -s 60 -k Return -s 100
logged "systemctl reboot --no-wall" "the arrows reach a row of the power list"
pass "the power button asks for the row picked"

# Opened and left: the letters, and Enter, are the password's.
wtype -s 100 -k Down -s 60 -k Down -s 60 "wrong" -s 60 -k Return -s 300
logged $'systemctl reboot --no-wall\nuser alice\nrefused' "typing with the list open is typing the password"
wtype -s 100 -k Down -s 60 -k Escape -s 60 "open sesame" -s 60 -k Return -s 100
logged $'systemctl reboot --no-wall\nuser alice\nrefused\nuser alice\nstart login-session' "the right password starts the session"
pass "the password reaches greetd whatever the power button was used for"

# With a face let in: a copy whose login file has Face Unlock's line.
kill $greetd $greeter 2>/dev/null || true
wait $greetd $greeter 2>/dev/null || true
mkdir -p "$test_tmp/anarchy/default/splash" "$test_tmp/anarchy/shell"
cp -r "$ROOT/default/splash/ui" "$test_tmp/anarchy/default/splash/ui"
cp -r "$ROOT/shell/Ui" "$test_tmp/anarchy/shell/Ui"
echo "auth       [success=done default=ignore] pam_mask.so" >"$test_tmp/pam"
sed -i "s|/etc/pam.d/greetd|$test_tmp/pam|" "$test_tmp/anarchy/default/splash/ui/greeter.qml"
echo "stranger" >"$test_tmp/face"
: >"$test_tmp/log"
python3 "$SHELL_TEST_DIR/fixtures/greeter/greetd.py" "$test_tmp/face.sock" "$test_tmp/log" "$test_tmp/face" &
greetd=$!
for (( i = 0; i < 100; i++ )); do
  [[ -S $test_tmp/face.sock ]] && ! shown && break
  sleep 0.05
done
PATH=$test_tmp/bin:$PATH GREETD_SOCK=$test_tmp/face.sock ANARCHY_GREETER_USER=alice \
  quickshell -n -p "$test_tmp/anarchy/default/splash/ui/greeter.qml" >>"$test_tmp/greeter.log" 2>&1 &
greeter=$!
for (( i = 0; i < 100; i++ )); do
  shown && break
  sleep 0.05
done
sleep 0.5

[[ ! -s $test_tmp/log ]] || fail "the login screen looks at nobody by itself" "$(cat "$test_tmp/log")"
wtype -s 100 -k Return -s 400
logged $'user alice\nlooked\ncancelled' "a stranger isn't let in, and the password can be typed again"
wtype -s 100 "wrong" -s 60 -k Return -s 300
logged $'user alice\nlooked\ncancelled\nuser alice\nrefused\ncancelled' "a wrong password is one with a face too"
echo "found" >"$test_tmp/face"
wtype -s 100 -k Return -s 300
logged $'user alice\nlooked\ncancelled\nuser alice\nrefused\ncancelled\nuser alice\nlooked\nstart login-session' "a face starts the session"
pass "Enter alone looks for a face, and typing is still the password"

if grep -E "TypeError|ReferenceError|is not a type|Cannot assign|Binding loop" "$test_tmp/greeter.log"; then
  fail "the login screen runs without errors"
fi
pass "the login screen runs without errors"
