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

PATH=$test_tmp/bin:$PATH GREETD_SOCK=$test_tmp/greetd.sock REYNARD_GREETER_USER=alice \
  quickshell -n -p "$ROOT/default/splash/ui/greeter.qml" >"$test_tmp/greeter.log" 2>&1 &
greeter=$!

shown() {
  hyprctl layers -j | jq -e '[.. | .namespace? // empty] | index("reynard-splash")' >/dev/null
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

# Picked and stopped, then picked and left alone.
wtype -s 100 -k Down -s 60 -k Down -s 60 -k Down -s 60 -k Down -s 60 -k Return -s 300 -k Escape \
  -s 100 -k Down -s 60 -k Down -s 60 -k Down -s 60 -k Return -s 3000
logged "systemctl reboot --no-wall" "the arrows reach a row of the power list"
pass "the power button asks for the row picked, unless a key stops it"

# Opened and left: the letters, and Enter, are the password's.
wtype -s 100 -k Down -s 60 -k Down -s 60 "wrong" -s 60 -k Return -s 300
logged $'systemctl reboot --no-wall\nuser alice\nrefused' "typing with the list open is typing the password"
wtype -s 100 -k Down -s 60 -k Escape -s 60 "open sesame" -s 60 -k Return -s 100
logged $'systemctl reboot --no-wall\nuser alice\nrefused\nuser alice\nstart login-session' "the right password starts the session"
pass "the password reaches greetd whatever the power button was used for"

# With a face let in: a copy whose login file has Face Unlock's line.
kill $greetd $greeter 2>/dev/null || true
wait $greetd $greeter 2>/dev/null || true
mkdir -p "$test_tmp/reynard/default/splash" "$test_tmp/reynard/shell"
cp -r "$ROOT/default/splash/ui" "$test_tmp/reynard/default/splash/ui"
cp -r "$ROOT/shell/Ui" "$test_tmp/reynard/shell/Ui"
echo "auth       [success=done default=ignore] pam_mask.so" >"$test_tmp/pam"
sed -i "s|/etc/pam.d/reynard-login|$test_tmp/pam|" "$test_tmp/reynard/default/splash/ui/greeter.qml"
echo "stranger" >"$test_tmp/face"
: >"$test_tmp/log"
python3 "$SHELL_TEST_DIR/fixtures/greeter/greetd.py" "$test_tmp/face.sock" "$test_tmp/log" "$test_tmp/face" &
greetd=$!
for (( i = 0; i < 100; i++ )); do
  [[ -S $test_tmp/face.sock ]] && ! shown && break
  sleep 0.05
done
PATH=$test_tmp/bin:$PATH GREETD_SOCK=$test_tmp/face.sock REYNARD_GREETER_USER=alice \
  quickshell -n -p "$test_tmp/reynard/default/splash/ui/greeter.qml" >>"$test_tmp/greeter.log" 2>&1 &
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

# With several people: the login screen starts on the last one, the arrows
# choose, and somebody who left their desktop open gets it back.
kill $greetd $greeter 2>/dev/null || true
wait $greetd $greeter 2>/dev/null || true
cat >"$test_tmp/bin/getent" <<'SH'
#!/bin/bash
printf '%s\n' "root:x:0:0::/root:/bin/bash" "alice:x:1000:1000::/home/alice:/bin/bash" "daemon:x:1500:1500::/:/usr/sbin/nologin" "bob:x:1001:1001::/home/bob:/bin/bash" "gone:x:1002:1002::/home/gone:/bin/bash"
SH
cat >"$test_tmp/bin/busctl" <<'SH'
#!/bin/bash
locked=false
[[ $* == *User1002* ]] && locked=true
printf '{"type":"s","data":"%s"}\n' "Bob O'Neil" ""
printf '{"type":"b","data":%s}\n' "$locked" false
SH
cat >"$test_tmp/bin/loginctl" <<'SH'
#!/bin/bash
case $1 in
  list-sessions) echo "4 1001 bob seat0 tty7" ;;
  show-session) printf 'User=1001\nClass=user\nSeat=seat0\nType=wayland\nState=online\n' ;;
esac
SH
chmod +x "$test_tmp/bin/"{getent,busctl,loginctl}
people=$(PATH=$test_tmp/bin:$PATH REYNARD_LOGIN_COLORS_DIR="$test_tmp/none" "$ROOT/default/splash/people")
[[ $(jq -r 'map("\(.user) \(.name) \(.session)") | join("|")' <<<"$people") == "alice Bob O'Neil |bob Bob O'Neil 4" ]] ||
  fail "the login screen offers people, and neither services nor locked accounts" "$people"
pass "the login screen offers people, and neither services nor locked accounts"

: >"$test_tmp/log"
python3 "$SHELL_TEST_DIR/fixtures/greeter/greetd.py" "$test_tmp/people.sock" "$test_tmp/log" &
greetd=$!
for (( i = 0; i < 100; i++ )); do
  [[ -S $test_tmp/people.sock ]] && ! shown && break
  sleep 0.05
done
PATH=$test_tmp/bin:$PATH GREETD_SOCK=$test_tmp/people.sock REYNARD_GREETER_USER=alice REYNARD_GREETER_LAST="$test_tmp/last" \
  quickshell -n -p "$ROOT/default/splash/ui/greeter.qml" >>"$test_tmp/greeter.log" 2>&1 &
greeter=$!
for (( i = 0; i < 100; i++ )); do
  shown && break
  sleep 0.05
done
sleep 1
# What was typed for alice isn't tried for bob.
wtype -s 100 "typed" -s 60 -k Right -s 60 -k Right -s 60 "open sesame" -s 60 -k Return -s 100
logged $'user bob\nstart resume' "a person who is still signed in is taken back to their desktop"
[[ $(<"$test_tmp/last") == "bob" ]] || fail "the login screen remembers who signed in" "$(cat "$test_tmp/last")"
pass "the login screen chooses between people and remembers the last"

if grep -E "TypeError|ReferenceError|is not a type|Cannot assign|Binding loop" "$test_tmp/greeter.log"; then
  fail "the login screen runs without errors"
fi
pass "the login screen runs without errors"
