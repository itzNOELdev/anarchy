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

mkdir -p "$test_tmp"/{bin,home,config/reynard,state/reynard/sessions,run,data/applications,work}
if ! spoor_bin=$(command -v spoor 2>/dev/null); then
  skip "spoor binary not on PATH; skipping spoor session integration tests"
  exit 0
fi
ln -s "$spoor_bin" "$test_tmp/bin/spoor"
entry() {
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\n%s\n' "$2" "$3" "${4:-}" >"$test_tmp/data/applications/$1.desktop"
}
entry foot Foot foot $'Categories=System;TerminalEmulator;\nX-TerminalArgExec=-e\nX-TerminalArgDir=--working-directory='
entry foot-server "Foot Server" "foot --server" "Categories=TerminalEmulator;"
entry notes Notes "notes --plain %U"
entry helium Helium "helium %U"
entry chatty Chatty "chatty"
entry broken Broken "broken"

cat >"$test_tmp/bin/uwsm-app" <<'SH'
#!/bin/bash
while [[ $1 != "--" ]]; do shift; done
shift
# In one go, as others write to it at the same time.
line=$(printf '%s ' "$REYNARD_SESSION_LAUNCH"; printf '[%s]' "$@")
printf '%s\n' "$line" >>"$TEST_TMP/started"
[[ $1 != "broken" ]] || exit 1
SH
# The desktop's side: everything is there a moment after it is started.
cat >"$test_tmp/bin/hyprctl" <<'SH'
#!/bin/bash
case $2 in
*busy*) [[ -e $TEST_TMP/busy ]] || { echo "error: not busy"; exit 1; } ;;
o.session.expect*) (sleep 1; kill -USR1 "$(sed -nE 's/^plan.*helper=([0-9]+).*/\1/p' "$XDG_RUNTIME_DIR/reynard-session-plan")") >/dev/null 2>&1 & ;;
esac
echo ok
SH
cat >"$test_tmp/bin/reynard-notification-send" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >"$TEST_TMP/notified"
SH
printf '#!/bin/bash\n' | tee "$test_tmp/bin/btop" >"$test_tmp/bin/mystery"
chmod +x "$test_tmp"/bin/*

touch "$test_tmp/work/a %20 plan.txt"
encoded="$test_tmp/work/a %25%20 plan.txt"
encoded=${encoded/\%25%20/%2520}
{
  printf 'session\tid=older\n'
  printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\tfolder=%s\texe=foot\n' "$test_tmp/work"
  printf 'window\taddress=0x2\tclass=foot\tpid=2\torder=2\tfolder=%s\tprogram=btop\texe=foot\n' "$test_tmp/work"
  printf 'window\taddress=0x3\tclass=helium\tpid=3\torder=3\texe=/opt/helium/helium\n'
  printf 'window\taddress=0x4\tclass=helium\tpid=3\torder=4\texe=/opt/helium/helium\n'
  printf 'window\taddress=0x5\tclass=notes\tpid=5\torder=5\tfiles=%s\texe=notes\n' "$encoded"
  printf 'window\taddress=0x6\tclass=mystery\tpid=6\torder=6\texe=%s\n' "$test_tmp/bin/mystery"
  printf 'window\taddress=0x7\tclass=chatty\tpid=7\torder=7\texe=chatty\n'
  printf 'window\taddress=0x8\tclass=broken\tpid=8\torder=8\texe=broken\n'
} >"$test_tmp/state/reynard/sessions/last"

session() {
  env HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/config" XDG_STATE_HOME="$test_tmp/state" XDG_RUNTIME_DIR="$test_tmp/run" \
    XDG_DATA_HOME="$test_tmp/data" XDG_DATA_DIRS="$test_tmp/none" TEST_TMP="$test_tmp" PATH="$test_tmp/bin:$PATH" SHELL=/bin/bash \
    timeout 20s "$ROOT/bin/reynard-session" "$@"
}

cat >"$test_tmp/config/reynard/session-extras.json" <<'JSON'
{ "programs": { "btop": "not as it should be" }, "agents": 7 }
JSON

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

[[ $(<"$test_tmp/notified") == *Broken*"reynard-session again --with $test_tmp/state/reynard/sessions/last 0x8" ]] ||
  fail "an app that doesn't start is named, and can be tried again" "$(cat "$test_tmp/notified")"
pass "an app that doesn't start is named, and can be tried again"

# One that is still opening isn't opened on top of itself.
touch "$test_tmp/busy"
: >"$test_tmp/started"
! session open || fail "a session doesn't open while another is"
[[ ! -s $test_tmp/started ]] || fail "a session doesn't open while another is" "$(cat "$test_tmp/started")"
rm "$test_tmp/busy"
pass "a session doesn't open while another is"

mkdir "$test_tmp/run/reynard-session-plan.new"
session open 2>/dev/null && fail "an unwritable plan must fail"
[[ ! -s $test_tmp/started ]] || fail "no app starts with a stale plan"
rmdir "$test_tmp/run/reynard-session-plan.new"
pass "an unwritable plan stops the launch"

session save --workspace Missing 2>/dev/null && fail "saving a workspace needs its id"
[[ ! -e $test_tmp/state/reynard/sessions/saved/Missing ]] || fail "the full desktop was saved instead"

# Tmux and Herdr come back as their own hotkeys open them.
printf '#!/bin/bash\n' | tee "$test_tmp/bin/tmux" >"$test_tmp/bin/herdr"
chmod +x "$test_tmp/bin/tmux" "$test_tmp/bin/herdr"
mkdir -p "$test_tmp/state/reynard/sessions/saved"
printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\texe=foot\tprogram=tmux\tfolder=%s\nwindow\taddress=0x2\tclass=org.reynard.herdr\tpid=2\torder=2\texe=foot\tprogram=herdr\tfolder=%s\n' "$test_tmp/work" "$test_tmp/work" >"$test_tmp/state/reynard/sessions/saved/Mux"
: >"$test_tmp/started"
session open Mux
[[ $(<"$test_tmp/started") == *"[tmux attach || tmux new -s Work]"* && $(<"$test_tmp/started") == *"[-e][herdr]"* ]] ||
  fail "tmux and herdr come back" "$(cat "$test_tmp/started")"
pass "tmux and herdr come back"

# A browser has all its windows back from one start, so one that is open is left alone.
mkdir -p "$test_tmp/state/reynard/sessions/saved"
printf 'window\taddress=0x1\tclass=helium\tpid=1\torder=1\texe=helium\nwindow\taddress=0x2\tclass=notes\tpid=2\torder=2\texe=notes\n' >"$test_tmp/state/reynard/sessions/saved/Work"
printf 'window\taddress=0x9\tclass=helium\tpid=9\torder=1\texe=helium\n' >"$test_tmp/state/reynard/sessions/now"
: >"$test_tmp/started"
session open Work
[[ $(<"$test_tmp/started") == "2 [notes][--plain]" ]] || fail "opening a session leaves a browser that is open alone" "$(cat "$test_tmp/started")"
pass "opening a session leaves a browser that is open alone"

[[ $(stat -c %a "$test_tmp/run/reynard-session-plan") == 600 ]] || fail "only the user can read what was started"
! session remove ../last 2>/dev/null && [[ -f $test_tmp/state/reynard/sessions/last ]] || fail "a name can't reach out of the saved sessions"
pass "what was started stays the user's own"

# What isn't known opens only once the user said so, and never as root.
saved="$test_tmp/state/reynard/sessions/saved"
printf '#!/bin/bash\n' | tee "$test_tmp/bin/wipe" >"$test_tmp/bin/sudo"
chmod +x "$test_tmp/bin/wipe" "$test_tmp/bin/sudo"
{
  printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\texe=foot\tfolder=%s\tprogram=wipe%%00--all\n' "$test_tmp/work"
  printf 'window\taddress=0x2\tclass=mystery\tpid=2\torder=2\texe=%s\n' "$test_tmp/bin/mystery"
} >"$saved/Odd"
: >"$test_tmp/started"
session open Odd
[[ $(<"$test_tmp/started") == "1 [foot][--working-directory=$test_tmp/work]" ]] || fail "unknown programs stay closed" "$(cat "$test_tmp/started")"
session app terminal:wipe open
session app mystery open
: >"$test_tmp/started"
session open Odd
[[ $(<"$test_tmp/started") == *'[_][wipe]'* && $(<"$test_tmp/started") == *"[$test_tmp/bin/mystery]"* && $(<"$test_tmp/started") != *--all* ]] ||
  fail "a program that was allowed opens, without what it was told" "$(cat "$test_tmp/started")"
pass "unknown programs open only once allowed, and never with what they were told"

# An app that can't start with what it had starts without it.
entry fussy Fussy "fussy %F"
sed -i 's/^\[\[ \$1 != "broken" \]\].*/& \n[[ $1 != "fussy" || $# == 1 ]] || exit 1/' "$test_tmp/bin/uwsm-app"
printf 'window\taddress=0x1\tclass=fussy\tpid=1\torder=1\texe=fussy\tfiles=%s\n' "$encoded" >"$saved/Fussy"
: >"$test_tmp/started"
session open Fussy
[[ $(<"$test_tmp/started") == *"[fussy][$test_tmp/work/a %20 plan.txt]"*"1 [fussy]" ]] || fail "an app opens without what keeps it from opening" "$(cat "$test_tmp/started")"
pass "an app opens without what keeps it from opening"

# A browser's settings change by one word, and only while they look as they should.
profile="$test_tmp/config/net.imput.helium/Default"
mkdir -p "$profile"
printf '{"profile":{"last_used":"Default"}}' >"${profile%/*}/Local State"
printf 'window\taddress=0x1\tclass=helium\tpid=1\torder=1\texe=helium\n' >"$saved/Browser"
rm "$test_tmp/state/reynard/sessions/now"
crashed='{"a": 1.0, "profile":{"exit_type":"Crashed","name":"\u00e9"}}'
printf '%s' "$crashed" >"$profile/Preferences"
session open Browser
[[ $(<"$profile/Preferences") == "${crashed/Crashed/Normal}" ]] || fail "a browser that crashed brings its windows back" "$(<"$profile/Preferences")"
printf '%s' "${crashed%\}}" >"$profile/Preferences"
session open Browser 2>/dev/null
[[ $(<"$profile/Preferences") == "${crashed%\}}" && $(tail -n 1 "$test_tmp/started") == *helium* ]] || fail "a file that isn't as it should be is left alone"
printf '%s' "$crashed" >"$profile/Preferences"
ln -s "host-$$" "${profile%/*}/SingletonLock"
session open Browser
[[ $(<"$profile/Preferences") == "$crashed" ]] || fail "a browser that is running keeps its settings to itself"
rm "${profile%/*}/SingletonLock"
printf '%s' "$crashed" >"$test_tmp/elsewhere"
for planted in link pipe; do
  rm "$profile/Preferences"
  if [[ $planted == "link" ]]; then
    ln -s "$test_tmp/elsewhere" "$profile/Preferences"
  else
    mkfifo "$profile/Preferences"
  fi
  : >"$test_tmp/started"
  session open Browser || fail "a $planted in place of a browser's settings holds nothing up"
  [[ $(<"$test_tmp/elsewhere") == "$crashed" && $(<"$test_tmp/started") == *helium* ]] || fail "a $planted in place of a browser's settings is left alone"
done
rm "$profile/Preferences"
printf '%s' "$crashed" >"$profile/Preferences"
ln -s "$test_tmp/elsewhere" "$profile/Preferences.reynard"
session open Browser
[[ $(<"$test_tmp/elsewhere") == "$crashed" && $(<"$profile/Preferences") == "${crashed/Crashed/Normal}" ]] || fail "a planted link is not written through"
pass "a browser's settings are only touched when that is safe"

# A conversation belongs to the account it was had with.
printf '#!/bin/bash\n' | tee "$test_tmp/bin/codex" >"$test_tmp/bin/reynard-agent"
chmod +x "$test_tmp/bin/codex" "$test_tmp/bin/reynard-agent"
mkdir -p "$test_tmp/second"
{
  printf 'window\taddress=0x1\tclass=foot\tpid=1\torder=1\texe=foot\tagent=codex\tconversation=c1\taccount=%s\n' "$test_tmp/second"
  printf 'window\taddress=0x2\tclass=org.reynard.codex\tpid=2\torder=2\texe=foot\tagent=codex\tconversation=c2\taccount=%s\n' "$test_tmp/second"
  printf 'window\taddress=0x3\tclass=org.reynard.codex\tpid=3\torder=3\texe=foot\tagent=codex\tconversation=c3\n'
  printf 'window\taddress=0x4\tclass=foot\tpid=4\torder=4\texe=foot\tagent=codex\tconversation=c4\taccount=/gone\n'
} >"$test_tmp/state/reynard/sessions/saved/Agents"
printf '{}' >"$test_tmp/config/reynard/session-extras.json"
: >"$test_tmp/started"
session open Agents
started=$(sort "$test_tmp/started")
[[ $started == *"[_][env][CODEX_HOME=$test_tmp/second][codex][resume][c1]"* &&
  $started == *"[_][reynard-agent][--account-home=$test_tmp/second][--inline][--agent][codex][--session][c2]"* &&
  $started == *"[_][reynard-agent][--account-home=][--inline][--agent][codex][--session][c3]"* && $started != *c4* ]] ||
  fail "a conversation opens with its own account" "$started"
pass "a conversation opens with its own account"

# Of a command only its program is written down, and of a title nothing.
bash -c 'read -r <&3' tool --password=hunter2 "--app=https://me:hunter2@mail.example/in?key=hunter2" 3< <(sleep 10) &
tool=$!
mkdir -p "$test_tmp/private/reynard/sessions"
ROOT="$ROOT" TOOL="$tool" XDG_STATE_HOME="$test_tmp/private" HYPRLAND_INSTANCE_SIGNATURE=test lua - <<'LUA' || fail "the session is written down"
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
local window = {
  mapped = true, address = "0x1", class = "tool", title = "mysql -phunter2", pid = tonumber(os.getenv("TOOL")), stable_id = "1",
  workspace = { id = 1, name = "1" }, at = { x = 0, y = 0 }, size = { x = 100, y = 100 },
}
hl = { get_windows = function() return { window } end, get_monitors = function() return {} end, on = function() end, timer = function() end, exec_cmd = function() end }
require("default.hypr.session").write()
LUA
kill "$tool" 2>/dev/null || true
written=$(<"$test_tmp/private/reynard/sessions/now")
[[ $written == *"class=tool"*"exe=bash"*"url=https://mail.example/in"* && $written != *hunter2* ]] || fail "no command or title is written down" "$written"
pass "no command or title is written down"

# One login without anything, and a saved session for every other.
session fresh on
session pick Odd
[[ $(session fresh) == "on" && $(session pick) == "Odd" ]] || fail "a session is picked for login"
session remove Odd
[[ -z $(session pick) ]] || fail "a session that is gone is not the one that opens"
pass "a session is picked for login"

# What Reynard offers has back what it can. Those named here have no way to.
known=$(jq -r '[.programs, .chromium, .firefox, .editors, .agents][] | keys[]' "$ROOT/default/reynard/session-extras.json")
missing=$(
  {
    jq -r '.[] | select(.agent) | .id' "$ROOT/default/reynard/software.json"
    grep -ohE 'flatpak_id="[^"]+"' "$ROOT/bin/reynard-default-browser" | cut -d'"' -f2
    for editor in $(grep -oE 'software_id="[^"]+"' "$ROOT/bin/reynard-default-editor" | cut -d'"' -f2 | sort -u); do
      jq -r --arg id "$editor" '.[] | select(.id == $id) | if .manager == "flatpak" then .ref else .id end' "$ROOT/default/reynard/software.json"
    done
  } | grep -vxE 'dsh|org\.ladybird\.Ladybird|com\.rokartur\.rscode|org\.gnu\.emacs' | grep -vxF "$known" || true
)
[[ -z $missing ]] || fail "every agent, browser and editor offered is known to sessions" "$missing"
pass "every agent, browser and editor offered is known to sessions"

# Command replay levels via the real spoor CLI.
replay_home="$test_tmp/replay"
mkdir -p "$replay_home/reynard/sessions"
replay_sess() {
  env HOME="$test_tmp/home" XDG_CONFIG_HOME="$replay_home" XDG_STATE_HOME="$replay_home" XDG_RUNTIME_DIR="$test_tmp/run" \
    XDG_DATA_HOME="$test_tmp/data" XDG_DATA_DIRS="$test_tmp/none" REYNARD_PATH="$ROOT" PATH="$test_tmp/bin:$PATH" \
    "$ROOT/bin/reynard-session" "$@"
}
[[ $(replay_sess commands) == "off" ]] || fail "command replay defaults to off"
[[ $(replay_sess commands on) == *harm* && $(replay_sess commands) == "on" ]] || fail "command replay on prints warning"
[[ $(replay_sess commands daredevil) == *"Nothing dangerous"* && $(replay_sess commands) == "daredevil" ]] || fail "command replay daredevil works"
replay_sess commands off
[[ $(replay_sess commands) == "off" ]] || fail "command replay turns off"
printf 'keep' >"$test_tmp/unrelated"
ln -s "$test_tmp/unrelated" "$replay_home/reynard/defaults/session-commands.new"
replay_sess commands on >/dev/null 2>&1 && fail "a failed replay setting must be reported"
[[ $(<"$test_tmp/unrelated") == "keep" && $(replay_sess commands) == "off" ]] || fail "a temporary link must not change another file or enable replay"
pass "command replay levels work cleanly via spoor CLI"

# What is kept by itself, by the user's choice: Hyprland's side as the next login begins,
# and spoor's CLI.
mkdir -p "$test_tmp/keeping/reynard/sessions/saved" "$test_tmp/keeping-config/reynard/defaults"
cat >"$test_tmp/next.lua" <<'LUA'
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
hl = { get_windows = function() return {} end, get_monitors = function() return {} end, on = function() end, timer = function() end, exec_cmd = function() end }
local session = require("default.hypr.session")
local last = session.last()
local classes = {}
for _, window in ipairs(last.window or {}) do
  table.insert(classes, window.class)
end
print(table.concat(classes, " "))
LUA
next_login() {
  rm -f "$keeping"/[123] "$keeping/last"
  [[ -z ${1:-} ]] || cp "$1" "$keeping/last"
  printf 'session\tid=old\nwindow\taddress=0x1\tclass=notes\tpid=1\nwindow\taddress=0x2\tclass=diary\tpid=2\n' >"$keeping/now"
  printf 'session\tid=old\nwindow\taddress=0x2\tpid=2\tprivate=1\n' >"$keeping/inside"
  ROOT="$ROOT" XDG_CONFIG_HOME="$test_tmp/keeping-config" XDG_STATE_HOME="$test_tmp/keeping" HYPRLAND_INSTANCE_SIGNATURE=new lua "$test_tmp/next.lua"
}
keeping="$test_tmp/keeping/reynard/sessions"
[[ $(next_login) == "notes" ]] || fail "a session is kept, without an app that never reopens"
printf 'session\tid=x\nwindow\taddress=0x1\tclass=chosen\tpid=1\n' >"$test_tmp/chosen"
for choice in manual off; do
  echo "$choice" >"$test_tmp/keeping-config/reynard/defaults/session-saving"
  [[ $(next_login "$test_tmp/chosen") == "chosen" && ! -e $keeping/1 && ! -e $keeping/inside && $(<"$keeping/now") != *notes* ]] ||
    fail "a session that is not to be kept is gone at the next login"
done

printf '[Desktop Entry]\nType=Application\nName=Diary\nExec=diary\n' >"$test_tmp/data/applications/diary.desktop"
keep_sess() {
  env HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/helper" XDG_STATE_HOME="$test_tmp/keeping" XDG_RUNTIME_DIR="$test_tmp/run" \
    XDG_DATA_HOME="$test_tmp/data" XDG_DATA_DIRS="$test_tmp/data" REYNARD_PATH="$ROOT" PATH="$test_tmp/bin:$PATH" \
    "$ROOT/bin/reynard-session" "$@"
}
[[ $(keep_sess saving) == "automatic" ]] || fail "saving defaults to automatic"
keep_sess app diary never
printf 'session\tid=x\nwindow\taddress=0x1\tclass=notes\torder=1\nwindow\taddress=0x2\tclass=diary\torder=2\n' >"$keeping/now"
keep_sess save First
grep -q 'class=notes' "$keeping/saved/First" && ! grep -q 'class=diary' "$keeping/saved/First" || fail "save excludes never-reopen app"
touch -d '@1000' "$keeping/saved/First"
printf '' >"$keeping/1"
keep_sess saving manual
[[ ! -e $keeping/1 ]] && grep -q 'class=notes' "$keeping/last" || fail "manual drops auto history and sets last to newest saved"
printf 'session\tid=x\nwindow\taddress=0x1\tclass=maps\torder=1\n' >"$keeping/now"
keep_sess save Second
grep -q 'class=maps' "$keeping/last" || fail "saving Second updates last"
keep_sess keep >/dev/null
[[ ! -e $keeping/now ]] || fail "manual keep removes now"
keep_sess remove Second
grep -q 'class=notes' "$keeping/last" || fail "removing Second restores First as last"
keep_sess saving off
[[ ! -e $keeping/last && -f $keeping/saved/First ]] || fail "off removes last and preserves saved sessions"
keep_sess saving automatic
printf 'session\tid=x\nwindow\taddress=0x1\tclass=maps\torder=1\nwindow\taddress=0x2\tclass=diary\torder=2\n' >"$keeping/now"
keep_sess keep >/dev/null
grep -q 'class=maps' "$keeping/now" && ! grep -q 'class=diary' "$keeping/now" || fail "automatic keep filters private app"
keep_sess login offer
[[ $(keep_sess login) == "offer" ]] || fail "login choice persists"
pass "sessions are kept as the user chose"
