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

# The chat of an agent that doesn't say which it has open is the one it wrote to, if
# nothing else can have written it.
mkdir -p "$test_tmp/agents/one" "$test_tmp/agents/two" "$test_tmp/chats/one"
printf '#!/bin/bash\nsleep 30\n' >"$test_tmp/agents/wise"
chmod +x "$test_tmp/agents/wise"
XDG_RUNTIME_DIR="$test_tmp/said" HOME="$test_tmp/home" REYNARD_PATH="$ROOT" XDG_CONFIG_HOME="$test_tmp/none" PYTHONDONTWRITEBYTECODE=1 python3 - "$ROOT/bin/reynard-session" "$test_tmp" <<'PY' || fail "an agent's chat is told by what it wrote"
import importlib.machinery, importlib.util, json, os, sqlite3, subprocess, sys, time

loader = importlib.machinery.SourceFileLoader("session", sys.argv[1])
session = importlib.util.module_from_spec(importlib.util.spec_from_loader("session", loader))
loader.exec_module(session)
tmp = os.path.realpath(sys.argv[2])


def start(folder):
    return subprocess.Popen([f"{tmp}/agents/wise"], cwd=f"{tmp}/agents/{folder}")


def is_told(what, where, pid, expected):
    chat = session.written_chat("wise", pid, where)
    if chat != expected:
        sys.exit(f"{what}: {chat!r}, not {expected!r}")


def chat_file(name, folder, age=0):
    path = f"{tmp}/chats/one/20261230_{name}.jsonl"
    with open(path, "w") as f:
        f.write(json.dumps({"cwd": f"{tmp}/agents/{folder}"}))
    os.utime(path, (time.time() - age,) * 2)


files, base = f"{tmp}/chats/*/*_ID.jsonl", f"{tmp}/chats/wise.db"
running = [start("one")]
try:
    time.sleep(0.2)
    chat_file("old", "one", age=600)
    is_told("nothing written", files, running[0].pid, "")
    chat_file("mine", "one")
    is_told("one chat", files, running[0].pid, "mine")
    chat_file("next", "one", age=-5)
    is_told("a newer one", files, running[0].pid, "next")
    running.append(start("two"))
    time.sleep(0.2)
    chat_file("theirs", "two", age=-9)
    is_told("another folder", files, running[0].pid, "next")
    with sqlite3.connect(base) as db:
        db.execute("create table session_v2 (id text, parent_id text, directory text, time_updated integer)")
        now = time.time() * 1000
        db.executemany("insert into session_v2 values (?, ?, ?, ?)", [
            ("ses_old", None, f"{tmp}/agents/one", now - 9e6), ("ses_mine", None, f"{tmp}/agents/one", now + 1000),
            ("ses_child", "ses_mine", f"{tmp}/agents/one", now + 5000), ("ses_theirs", None, f"{tmp}/agents/two", now + 9000)])
    is_told("a database", base, running[0].pid, "ses_mine")
    with open(f"{tmp}/chats/bad.db", "w") as f:
        f.write("no database")
    is_told("a broken database", f"{tmp}/chats/bad.db", running[0].pid, "")
    running.append(start("one"))
    time.sleep(0.2)
    is_told("two in a folder", files, running[0].pid, "")

    # Unless the agent says it itself (default/agents/pi).
    session.extras["agents"]["wise"] = {"chats": files}
    said = f"{session.RUNTIME}/reynard-agent-chats"
    os.makedirs(said)
    for process, chat in ((running[0], "mine"), (running[2], "next")):
        with open(f"{said}/{process.pid}", "w") as f:
            f.write(chat)
    for process, chat in ((running[0], "mine"), (running[2], "next")):
        assert session.conversation("wise", process.pid, ["wise"]) == chat, "two in a folder have each other's chat"
    with open(f"{said}/{running[0].pid}", "w") as f:
        f.write("unsaid")
    assert session.conversation("wise", running[0].pid, ["wise"]) == "", "a chat with nothing in it can't be opened"
    with open(f"{said}/{running[0].pid}", "w") as f:
        f.write("--mine")
    os.utime(f"{said}/{running[2].pid}", (1, 1))
    for process in (running[0], running[2]):
        assert session.said_chat("wise", process.pid) is None, "what is no chat, or an earlier process said, counts"
finally:
    for process in running:
        process.kill()
PY
pass "an agent's chat is told by what it wrote"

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

# A terminal's tabs, and which of several windows of one Ghostty they are in.
mkdir -p "$test_tmp/tabs/a b"
printf '#!/bin/bash\n' | tee "$test_tmp/bin/btop" >"$test_tmp/bin/evil"
chmod +x "$test_tmp/bin/btop" "$test_tmp/bin/evil"
XDG_RUNTIME_DIR="$test_tmp/run" XDG_DATA_DIRS="$test_tmp/data" PATH="$test_tmp/bin:$PATH" HOME="$test_tmp/home" REYNARD_PATH="$ROOT" XDG_CONFIG_HOME="$test_tmp/none" PYTHONDONTWRITEBYTECODE=1 \
  python3 - "$ROOT/bin/reynard-session" "$test_tmp" <<'PY' || fail "a terminal's tabs and splits come back"
import importlib.machinery, importlib.util, json, os, sys

loader = importlib.machinery.SourceFileLoader("session", sys.argv[1])
session = importlib.util.module_from_spec(importlib.util.spec_from_loader("session", loader))
loader.exec_module(session)
folder = f"{sys.argv[2]}/tabs/a b"
os.makedirs(f"{sys.argv[2]}/data/applications", exist_ok=True)
for name, run in (("kitty", "kitty"), ("com.mitchellh.ghostty", "launch-ghostty")):
    with open(f"{sys.argv[2]}/data/applications/{name}.desktop", "w") as f:
        f.write(f"[Desktop Entry]\nType=Application\nName=T\nExec={run}\nCategories=TerminalEmulator;\nX-TerminalArgExec=-e\nX-TerminalArgDir=--working-directory=\n")


def command(cls, tabs):
    return session.App({"class": cls, "address": "0x1", "folder": folder, "tabs": tabs if isinstance(tabs, str) else json.dumps(tabs)}).command()


tabs = [
    {"layout": "splits", "splits": {"one": 1, "two": {"one": 2, "two": 3, "across": False, "share": 0.5}, "across": True, "share": 0.7},
     "panes": [{"id": 1, "folder": folder}, {"id": 2, "folder": folder, "program": "btop"}, {"id": 3, "folder": folder, "program": "evil", "active": True}]},
    {"layout": "fat\nlaunch evil", "active": True, "panes": [{"id": 4, "folder": folder + "\nlaunch evil"}]},
]
run = command("kitty", tabs)
assert run[:2] == ["kitty", "--session"], run
text = open(run[2]).read()
assert "vsplit --bias=30 --var reynard_pane=2" in text and "hsplit --bias=50 --var reynard_pane=3" in text, text
assert f"'--cwd={folder}'" in text and "btop" in text and text.endswith("focus_tab 1\n"), text
assert "evil" not in text, "a program nobody knows, or one written into a name, would run: " + text
assert os.stat(run[2]).st_mode & 0o77 == 0, "others can read it"

run = command("com.mitchellh.ghostty", tabs)
assert run[0] == "bash" and run[-1].count("+new-tab") == 1 and "evil" not in " ".join(run), run

# Whatever is wrong with the tabs, the window comes back.
for bad in ("{", "[]", "[1]", '[{"panes":1}]', '[{"panes":[1]}]', '[{"panes":[]}]', '[{"panes":[{"id":1}],"splits":{"one":8,"two":9}}]', "[" * 5000,
            '[{"panes":[{"id":1}],"splits":' + '{"two":1,"one":' * 1000 + "1" + "}" * 1000 + "}]"):
    for cls, start in (("kitty", "kitty"), ("com.mitchellh.ghostty", "launch-ghostty")):
        run = command(cls, bad)
        assert start in " ".join(run), (bad[:40], run)

# A shell began as its window did, or in the one that was in use.
session.started_at = {1: 100, 2: 200, 3: 150, 4: 260, 5: 300}.get
windows = [{"uses": "100 250 "}, {"uses": "200 290"}]
assert session.shells_by_window(windows, [1, 2, 3, 4, 5]) == [[1, 3, 4], [2, 5]], session.shells_by_window(windows, [1, 2, 3, 4, 5])
PY
pass "a terminal's tabs and splits come back"

# Whole commands, which are kept and run again only while the user has that on.
printf '#!/bin/bash\nsleep 30\n' >"$test_tmp/bin/serve"
chmod +x "$test_tmp/bin/serve"
XDG_RUNTIME_DIR="$test_tmp/run" XDG_STATE_HOME="$test_tmp/replay" XDG_DATA_DIRS="$test_tmp/data" PATH="$test_tmp/bin:$PATH" HOME="$test_tmp/home" REYNARD_PATH="$ROOT" XDG_CONFIG_HOME="$test_tmp/replay" PYTHONDONTWRITEBYTECODE=1 \
  python3 - "$ROOT/bin/reynard-session" "$test_tmp" <<'PY' || fail "whole commands run again only while that is on"
import contextlib, importlib.machinery, importlib.util, io, json, os, pty, signal, sys, time

loader = importlib.machinery.SourceFileLoader("session", sys.argv[1])
session = importlib.util.module_from_spec(importlib.util.spec_from_loader("session", loader))
loader.exec_module(session)
tmp = sys.argv[2]
folder = f"{tmp}/tabs/a b"

for bad in (["sudo", "serve"], ["env", "A=1", "sudo", "serve"], ["bash", "-c", "cd /x && rm -rf y"], ["bash", "-c", "x=$(/bin/rm y)"], ["/usr/bin/rm", "x"],
            ["mkfs.ext4", "x"], ["find", ".", "-exec", "rm", "{}", ";"], ["serve", "--password=x"], ["serve", "--api-key", "x"], ["serve", "TOKEN=x"],
            ["mysql", "-px"], ["curl", "-u", "a:b", "x"], ["serve", "https://a:b@x"], ["serve", "a\nb"], ["serve", "\x1b[2J"], ["serve", "x" * 5000], [""], []):
    assert not session.may_repeat(bad), f"{bad[:3]} may run again"
for good in (["npm", "run", "dev"], ["serve", "--port", "80", "a b"], ["vim", "compass.txt"], ["ssh", "me@host"], ["python3", "-m", "http.server"]):
    assert session.may_repeat(good), f"{good} may not run again"


def typed(line):
    """What is noted of a shell that was told this."""
    pid, fd = pty.fork()
    if not pid:
        os.chdir(folder)
        os.execvp("bash", ["bash", "--norc", "--noprofile", "-i"])
    try:
        time.sleep(0.4)
        os.write(fd, line.encode() + b"\n")
        time.sleep(0.6)
        window = {}
        session.note_terminal(window, pid)
        return window
    finally:
        with contextlib.suppress(OSError):
            os.killpg(int(session.stat_of(pid)[5]), signal.SIGKILL)
        os.kill(pid, signal.SIGKILL)
        os.close(fd)
        os.waitpid(pid, 0)


def again(window):
    return " ".join(session.App({"class": "kitty", "address": "0x1", "folder": folder, **window}).inside())


def ask(*args):
    with contextlib.redirect_stdout(io.StringIO()) as out:
        session.main(list(args))
    return out.getvalue().strip()


command = "serve\0--port\0a b"
assert ask("commands") == "off", "it is on by itself"
assert "command" not in typed("serve --port 'a b'"), "a command is written down while that is off"
assert "--port" not in again({"command": command}), "a command runs again while that is off"

assert "harm" in ask("commands", "on") and ask("commands") == "on", "it doesn't say what it can do"
window = typed("serve --port 'a b'")
assert window.get("command", "").endswith("serve\0--port\0a b"), window
assert window["folder"] == os.path.realpath(folder), window
assert "--port a b" in again(window), again(window)
for line in ("serve | cat", "serve >out", "serve --password=hunter2", ""):
    assert not typed(line).get("command"), f"{line!r} is written down"
assert "--port" not in again({"command": "gone\0--port"}), "a program that is gone is run"
assert "sudo" not in again({"command": "sudo\0serve"}), "a session someone changed runs something as root"
ask("app", "terminal:serve", "never")
assert "--port" not in again({"command": command}), "what may never open is run again"
ask("app", "terminal:serve", "open")

# A daredevil has the dangerous ones back too, and nobody else does.
for bad in (["reboot"], ["sudo", "reboot"], ["bash", "-c", "sleep 1; reboot"], ["systemctl", "--user", "exit"], ["hyprctl", "dispatch", "exit"], ["serve", "a\nb"]):
    assert not session.may_dare(bad), f"{bad} would end every session"
dangerous = {
    "serve --password=hunter2": "--password=hunter2",
    "serve a <in.txt | serve 'b c' >>out.txt 2>&1": "bash",
    "serve >/dev/null": "bash",
}
open(f"{folder}/in.txt", "w").close()
for line in dangerous:
    window = typed(line)
    assert "command" not in window and "dared" not in window, f"{line!r} is written down without asking for it"
ask("commands", "daredevil")
assert ask("commands") == "daredevil"
for line, part in dangerous.items():
    window = typed(line)
    assert "command" not in window and window.get("dared"), (line, window)
    assert part in window["dared"] and again(window), (line, window)
piped = typed("serve a <in.txt | serve 'b c' >>out.txt 2>&1")["dared"].split("\0")
real = os.path.realpath(folder)
assert piped[:2] == ["bash", "-c"] and piped[2] == f"/bin/bash {tmp}/bin/serve a <'{real}/in.txt' | /bin/bash {tmp}/bin/serve 'b c' >>'{real}/out.txt' 2>&1", piped
assert not typed("serve | while read x; do :; done").get("dared"), "a part that can't be told is written down as all of it"
assert again(typed("serve --port 'a b'")), "a harmless one stays behind"
root = {"dared": "sudo\0serve"}
assert "sudo serve" in again(root), again(root)
ask("app", "terminal:serve", "never")
assert not again({"dared": "bash\0-c\0serve a | serve b"}), "what may never open is in a pipe"
ask("app", "terminal:serve", "open")

# One that ends the session from inside a script doesn't get to do so for ever.
os.makedirs(session.DIR, exist_ok=True)
session.watch_for_loops()
assert again(root), "the first login leaves something out"
session.write_session(f"{session.DIR}/last", [("session", {})])
session.watch_for_loops()
assert not again(root) and again({"command": command}), "a session that ended at once does so again"
session.watch_for_loops()
assert again(root), "it is left out for good"
os.utime(session.DARED, (1, 1))
session.watch_for_loops()
assert again(root), "a session that lasted is taken for one that didn't"

# One step down, only what is dangerous is erased.
tabs = json.dumps([{"panes": [{"id": 1, "folder": folder, "command": command, "dared": "sudo\0secretly"}]}])
session.write_session(session.INSIDE, [("window", {"address": "0x1", "command": command, "dared": "sudo\0secretly", "tabs": tabs})])
ask("commands", "on")
text = open(session.INSIDE).read()
assert "secretly" not in text and text.count("serve") == 2, text
assert not again(root), "someone careful has a daredevil's command run"

# Turned off, nothing of it is left, and the rest is.
tabs = json.dumps([{"panes": [{"id": 1, "folder": folder, "command": command}]}], separators=(",", ":"))
kept = f"{session.SAVED}/Kept"
os.makedirs(session.SAVED, exist_ok=True)
for path in (kept, f"{session.DIR}/now", f"{session.DIR}/last", session.INSIDE):
    session.write_session(path, [("window", {"address": "0x1", "class": "kitty", "folder": folder, "command": command, "tabs": tabs})])
os.utime(kept, (1000, 1000))
ask("commands", "off")
for path in (kept, f"{session.DIR}/now", f"{session.DIR}/last", session.INSIDE):
    text = open(path).read()
    assert "serve" not in text and "class=kitty" in text and "panes" in text, (path, text)
assert os.path.getmtime(kept) == 1000, "a saved session looks newer than it is"
PY
pass "whole commands run again only while that is on"

# What is kept by itself, by the user's choice: Hyprland's side as the next login begins,
# and the helper's.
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
XDG_RUNTIME_DIR="$test_tmp/run" XDG_STATE_HOME="$test_tmp/keeping" XDG_DATA_DIRS="$test_tmp/data" PATH="$test_tmp/bin:$PATH" HOME="$test_tmp/home" REYNARD_PATH="$ROOT" XDG_CONFIG_HOME="$test_tmp/helper" PYTHONDONTWRITEBYTECODE=1 \
  python3 - "$ROOT/bin/reynard-session" <<'PY' || fail "sessions are kept as the user chose"
import contextlib, importlib.machinery, importlib.util, io, os, sys

loader = importlib.machinery.SourceFileLoader("session", sys.argv[1])
session = importlib.util.module_from_spec(importlib.util.spec_from_loader("session", loader))
loader.exec_module(session)
session.tell_hyprland = lambda lua: "ok"


def ask(*args):
    with contextlib.redirect_stdout(io.StringIO()) as out:
        session.main(list(args))
    return out.getvalue().strip()


def open_now(*classes):
    session.write_session(f"{session.DIR}/now", [("session", {"id": "x"})] + [("window", {"address": f"0x{n}", "class": c, "order": str(n)}) for n, c in enumerate(classes, 1)])


def kept(path):
    return [window["class"] for window in session.windows_of(session.read_session(path))]


last = f"{session.DIR}/last"
assert ask("saving") == "automatic"
session.put(session.RULES, "never diary\n")
open_now("notes", "diary")
ask("save", "First")
assert kept(f"{session.SAVED}/First") == ["notes"], "an app that never reopens is written down"
os.utime(f"{session.SAVED}/First", (1000, 1000))
session.write_session(f"{session.DIR}/1", [])
ask("saving", "manual")
assert not os.path.exists(f"{session.DIR}/1") and kept(last) == ["notes"], "what was kept before stays, or what was saved is not the last"
open_now("maps")
ask("save", "Second")
assert kept(last) == ["maps"], "the last one is not the last that was saved"
ask("keep")
assert not os.path.exists(f"{session.DIR}/now"), "what is open is kept after logging out"
ask("remove", "Second")
assert kept(last) == ["notes"], "one that was removed still opens"
ask("saving", "off")
assert not os.path.exists(last) and kept(f"{session.SAVED}/First") == ["notes"], "off keeps the last one, or takes what the user saved"
ask("saving", "automatic")
open_now("maps", "diary")
ask("keep")
assert kept(f"{session.DIR}/now") == ["maps"]
assert ask("login", "offer") == "" and ask("login") == "offer"
PY
pass "sessions are kept as the user chose"
