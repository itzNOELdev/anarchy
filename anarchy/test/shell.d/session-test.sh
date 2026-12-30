#!/bin/bash

source "$(dirname "$0")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

ROOT="$ROOT" lua - <<'LUA' || fail "a dwindle's splits are found in its boxes"
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
hl = { get_config = function() return 0 end }
local tiles = require("default.hypr.tiles")
local function tile(window, x, y, w, h)
  return { window = window, x = x, y = y, w = w, h = h }
end

-- a | b over c, with the gap between them split in half.
local tree = tiles.splits({ tile("c", 610, 510, 390, 490), tile("a", 0, 0, 590, 1000), tile("b", 610, 0, 390, 490) })
assert(tree.axis == "x" and math.abs(tree.share - 1.2) < 0.001 and tree.first.window == "a", "the first split is not where it was")
assert(tree.second.axis == "y" and tree.second.first.window == "b" and tree.second.second.window == "c", "the second side is not split as it was")

-- Boxes stop short of a split by the gap and border, but not at the edge of the screen.
tree = tiles.splits({ tile("a", 0, 0, 693, 1000), tile("b", 707, 0, 293, 493), tile("c", 707, 507, 129, 493), tile("d", 850, 507, 150, 493) })
assert(math.abs(tree.second.share - 1) < 0.001 and math.abs(tree.second.second.share - 2 * 143 / 300) < 0.001)

-- Around a middle, no line goes from one side to the other.
assert(not tiles.splits({
  tile("a", 0, 0, 600, 300), tile("b", 610, 0, 300, 600), tile("c", 310, 610, 600, 300), tile("d", 0, 310, 300, 600), tile("e", 310, 310, 290, 290),
}), "splits were made up for boxes that have none")
LUA
pass "a dwindle's splits are found in its boxes"

mkdir -p "$test_tmp"/{bin,home,config/anarchy,state/anarchy/sessions,run,data/applications,work}
entry() {
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n%s\n' "$2" "$3" "${4:-}" >"$test_tmp/data/applications/$1.desktop"
}
entry foot Foot foot $'X-TerminalArgExec=-e\nX-TerminalArgDir=--working-directory='
entry foot-server "Foot Server" "foot --server"
entry notes Notes "notes --plain %U"
entry helium Helium "helium %U"
entry chatty Chatty "chatty"
entry broken Broken "broken"

cat >"$test_tmp/bin/uwsm-app" <<'SH'
#!/bin/bash
while [[ $1 != "--" ]]; do shift; done
shift
{ printf '%s ' "$ANARCHY_SESSION_LAUNCH"; printf '[%s]' "$@"; echo; } >>"$TEST_TMP/started"
[[ $1 != "broken" ]] || exit 1
SH
# The desktop's side: everything is there as soon as the app that fails has.
cat >"$test_tmp/bin/hyprctl" <<'SH'
#!/bin/bash
case $2 in
o.session.gone*) sleep 0.5; kill -USR1 "$(sed -nE 's/^plan.*helper=([0-9]+).*/\1/p' "$XDG_RUNTIME_DIR/anarchy-session-plan")" ;;
esac
echo ok
SH
cat >"$test_tmp/bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >"$TEST_TMP/notified"
SH
printf '#!/bin/bash\n' >"$test_tmp/bin/btop"
chmod +x "$test_tmp"/bin/*

touch "$test_tmp/work/a %20 plan.txt"
encoded="$test_tmp/work/a %25%20 plan.txt"
encoded=${encoded/\%25%20/%2520}
{
  printf 'session\tid=older\n'
  printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\tfolder=%s\targs=foot%%00-e%%00rm%%00-r%%00photos\n' "$test_tmp/work"
  printf 'window\taddress=0x2\tclass=foot\tpid=2\torder=2\tfolder=%s\tprogram=btop\targs=foot\n' "$test_tmp/work"
  printf 'window\taddress=0x3\tclass=helium\tpid=3\torder=3\targs=/opt/helium/helium --type=x\n'
  printf 'window\taddress=0x4\tclass=helium\tpid=3\torder=4\targs=/opt/helium/helium --type=x\n'
  printf 'window\taddress=0x5\tclass=notes\tpid=5\torder=5\tfiles=%s\targs=notes\n' "$encoded"
  printf 'window\taddress=0x6\tclass=mystery\tpid=6\torder=6\targs=/usr/bin/mystery%%00--delete\n'
  printf 'window\taddress=0x7\tclass=chatty\tpid=7\torder=7\targs=chatty\n'
  printf 'window\taddress=0x8\tclass=broken\tpid=8\torder=8\targs=broken\n'
} >"$test_tmp/state/anarchy/sessions/last"

session() {
  env HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/config" XDG_STATE_HOME="$test_tmp/state" XDG_RUNTIME_DIR="$test_tmp/run" \
    XDG_DATA_HOME="$test_tmp/data" XDG_DATA_DIRS="$test_tmp/none" TEST_TMP="$test_tmp" PATH="$test_tmp/bin:$PATH" SHELL=/bin/bash \
    timeout 20s "$ROOT/bin/anarchy-session" "$@"
}

session app chatty never
session open
started=$(sort "$test_tmp/started")
expected=$(
  printf '1 [foot][--working-directory=%s]\n' "$test_tmp/work"
  printf '2 [foot][--working-directory=%s][-e][bash][-c]["$@"; exec "${SHELL:-bash}"][_][btop]\n' "$test_tmp/work"
  printf '3 [helium][--restore-last-session]\n'
  printf '4 [notes][--plain][%s]\n' "$test_tmp/work/a %20 plan.txt"
  printf '5 [broken]\n'
)
[[ $started == "$expected" ]] || fail "apps start from their entries, and no command runs twice" "$(diff <(echo "$expected") <(echo "$started"))"
pass "apps start from their entries, and no command runs twice"

[[ $(<"$test_tmp/notified") == *Broken*"anarchy-session again --with $test_tmp/state/anarchy/sessions/last 0x8" ]] ||
  fail "an app that doesn't start is named, and can be tried again" "$(cat "$test_tmp/notified")"
pass "an app that doesn't start is named, and can be tried again"

# Tmux and Herdr come back as their own hotkeys open them.
printf '#!/bin/bash\n' | tee "$test_tmp/bin/tmux" >"$test_tmp/bin/herdr"
chmod +x "$test_tmp/bin/tmux" "$test_tmp/bin/herdr"
mkdir -p "$test_tmp/state/anarchy/sessions/saved"
printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\targs=foot\tprogram=tmux\tfolder=%s\nwindow\taddress=0x2\tclass=org.anarchy.herdr\tpid=2\torder=2\targs=foot\tprogram=herdr\tfolder=%s\n' "$test_tmp/work" "$test_tmp/work" >"$test_tmp/state/anarchy/sessions/saved/Mux"
: >"$test_tmp/started"
session open Mux
[[ $(<"$test_tmp/started") == *"[tmux attach || tmux new -s Work]"* && $(<"$test_tmp/started") == *"[-e][herdr]"* ]] ||
  fail "tmux and herdr come back" "$(cat "$test_tmp/started")"
pass "tmux and herdr come back"

# A browser has all its windows back from one start, so one that is open is left alone.
mkdir -p "$test_tmp/state/anarchy/sessions/saved"
printf 'window\taddress=0x1\tclass=helium\tpid=1\torder=1\targs=helium\nwindow\taddress=0x2\tclass=notes\tpid=2\torder=2\targs=notes\n' >"$test_tmp/state/anarchy/sessions/saved/Work"
printf 'window\taddress=0x9\tclass=helium\tpid=9\torder=1\targs=helium\n' >"$test_tmp/state/anarchy/sessions/now"
: >"$test_tmp/started"
session open Work
[[ $(<"$test_tmp/started") == "2 [notes][--plain]" ]] || fail "opening a session leaves a browser that is open alone" "$(cat "$test_tmp/started")"
pass "opening a session leaves a browser that is open alone"

[[ $(stat -c %a "$test_tmp/run/anarchy-session-plan") == 600 ]] || fail "only the user can read what was started"
! session remove ../last 2>/dev/null && [[ -f $test_tmp/state/anarchy/sessions/last ]] || fail "a name can't reach out of the saved sessions"
pass "what was started stays the user's own"
