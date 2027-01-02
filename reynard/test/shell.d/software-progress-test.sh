#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/state" "$tmp/data/flatpak/exports/share/icons/hicolor/"{64x64,256x256}/apps
export TEST_LOG="$tmp/log" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" REYNARD_SOFTWARE_CATALOG="$tmp/catalog.json"
unset SSH_CONNECTION
touch "$tmp/data/flatpak/exports/share/icons/hicolor/"{64x64,256x256}/apps/org.blender.Blender.png

cat >"$tmp/catalog.json" <<'JSON'
[
  { "id": "blender", "name": "Blender", "manager": "flatpak", "ref": "org.blender.Blender" },
  { "id": "claude", "name": "Claude Code", "manager": "mise", "ref": "claude@latest" },
  { "id": "one", "name": "One", "manager": "mise", "ref": "one" },
  { "id": "two", "name": "Two", "manager": "mise", "ref": "two" },
  { "id": "game", "name": "Game", "manager": "mise", "ref": "game", "edition": "gx" },
  { "id": "chat", "name": "Chat", "manager": "mise", "ref": "chat", "with": "one" },
  { "id": "vpn", "name": "VPN", "manager": "installer", "ref": "vpn", "terminal": true }
]
JSON

cat >"$tmp/bin/reynard-notification-send" <<'SH'
#!/bin/bash
printf '%s|' "$@" >>"$TEST_LOG"
echo >>"$TEST_LOG"
echo 7
SH
printf '#!/bin/bash\ncat "$TEST_LOG.server" 2>/dev/null\n' >"$tmp/bin/busctl"
printf '#!/bin/bash\necho "$*" >>"$TEST_LOG.dismissed"\n' >"$tmp/bin/reynard-shell"
printf '#!/bin/bash\necho "$*"\n' >"$tmp/bin/reynard-i18n"
printf '#!/bin/bash\necho "$*" >"$TEST_LOG.terminal"\n' >"$tmp/bin/reynard-launch-floating-terminal-with-presentation"
# Each case below writes the installer's behaviour to $TEST_LOG.install.
printf '#!/bin/bash\n[[ $1 == "data" ]] && { cat "$TEST_LOG.data" 2>/dev/null; exit; }\n[[ ! -t 0 && -t 1 ]] || { echo "error: wrong terminals"; exit 9; }\nsource "$TEST_LOG.install"\n' >"$tmp/bin/reynard-software"

# Let the runner observe each stage before the installer advances.
cat >"$tmp/bin/wait-for-log" <<'SH'
#!/bin/bash
for ((i = 0; i < 100; i++)); do
  grep -Fq -- "$1" "$TEST_LOG" 2>/dev/null && exit 0
  sleep 0.05
done
exit 1
SH
chmod +x "$tmp/bin"/*
export PATH="$tmp/bin:$ROOT/bin:$PATH"

follow() { "$ROOT/bin/reynard-software-progress" --foreground install "$@"; }

# What Flatpak draws on a PTY, no-break spaces and all, in another language.
cat >"$TEST_LOG.install" <<'SH'
printf ' 1.     org.blender.Blender.Locale   stable   i   flathub   < 380.0\u00a0MB (partial)\r\n'
printf ' 2.     org.blender.Blender          stable   i   flathub   < 340.0\u00a0MB\r\n\r\n'
printf '\e[?25l\e[6nInstallerer 1/2… \e[2m█████\e[22m      50%%  747.7\u00a0kB/s  00:19\e]9;4;1;50\e\\\e[6n\r'
wait-for-log '--progress|25|' || exit 1
printf 'Installerer 2/2… \e[2m█████▏\e[22m     60%%  9.1\u00a0MB/s  00:03\e]9;4;1;60\e\\\e[6n\r'
wait-for-log '--progress|80|' || exit 1
SH
follow blender
grep -Fq -- '-r|7|--sticky|--transient|-g|' "$TEST_LOG" || fail "progress stays in one card" "$(<"$TEST_LOG")"
grep -Fq -- '|install.title Blender|--body-text|install.downloadingSpeed 340 MB 0.7|' "$TEST_LOG" ||
  fail "a download says its size and speed" "$(<"$TEST_LOG")"
[[ $(tail -n 1 "$TEST_LOG") == *"|--image|$tmp/data/flatpak/exports/share/icons/hicolor/256x256/apps/org.blender.Blender.png|install.ready Blender|--exec|uwsm-app|--|gtk-launch|org.blender.Blender|" ]] ||
  fail "a finished install shows its app and opens it" "$(tail -n 1 "$TEST_LOG")"
pass "a Flatpak install is followed in one notification, whatever its language"

: >"$TEST_LOG"
cat >"$TEST_LOG.install" <<'SH'
printf '\e[2mmise\e[0m \e[36m███\e[0m\e[2m░░░\e[0m 1/2 · 6.0s\r\n'
printf '  \e[34mclaude\e[0m@2.1.358  downloading  6.0s  81.7/163.4 MB · 9.1 MB/s\r\n'
wait-for-log '--progress|75|' || exit 1
reynard-software-note "Look in the tray"
SH
follow claude
grep -Fq 'install.downloadingSpeed 163 MB 9|' "$TEST_LOG" || fail "a mise download says its size and speed" "$(<"$TEST_LOG")"
[[ $(tail -n 1 "$TEST_LOG") == *'install.ready Claude Code|--body-text|Look in the tray|' ]] ||
  fail "an installer's note ends up in the notification" "$(tail -n 1 "$TEST_LOG")"
pass "a mise install is followed too, and ends with the installer's note"

: >"$TEST_LOG"
printf 'printf "Installing… ███ 100%%%%  2.2 MB/s  00:00\\e[31merror: \\e[0mno space left\\r\\n"; echo bye; exit 3\n' >"$TEST_LOG.install"
status=0
follow claude || status=$?
(( status == 3 )) || fail "a failed install keeps its status" "$status"
result=$(tail -n 1 "$TEST_LOG")
[[ $result == *"--sticky|"*"install.failed Claude Code|--body-text|error: no space left|"*"install.retry|$ROOT/bin/reynard-software-progress|install|claude|"* ]] ||
  fail "a failed install says why, stays, and can be tried again" "$result"
log=$(ls "$tmp"/state/reynard/installs/install-claude-*.log)
[[ $result == *"install.log|reynard-launch-tui|"*"|$log|"* ]] || fail "a failed install links its log" "$result"
grep -Fq 'error: no space left' "$log" || fail "the log has the output"
pass "a failed install says why, and links its log and a terminal"

# An app the installer opens keeps the PTY; the install is over all the same.
: >"$TEST_LOG"
echo 'sleep 20 & echo $! >"$TEST_LOG.pid"' >"$TEST_LOG.install"
status=0
timeout 5 "$ROOT/bin/reynard-software-progress" --foreground install claude || status=$?
kill "$(<"$TEST_LOG.pid")"
(( status == 0 )) || fail "an install ends when its command does" "$status"
pass "an install ends with its command, not with an app it opened"

: >"$TEST_LOG"
cat >"$TEST_LOG.install" <<'SH'
if [[ $2 == "one" ]]; then
  touch "$TEST_LOG.running"
  wait-for-log install.waiting
fi
echo "$2" >>"$TEST_LOG.order"
SH
follow one &
until [[ -e $TEST_LOG.running ]]; do sleep 0.05; done
follow two
wait
[[ $(<"$TEST_LOG.order") == $'one\ntwo' ]] || fail "installs queue" "$(<"$TEST_LOG.order")"
grep -Fq 'install.title Two|--body-text|install.waiting|' "$TEST_LOG" || fail "a queued install says it is waiting"
pass "installs queue behind one another"

: >"$TEST_LOG"
echo here >"$TEST_LOG.server"
echo 'touch "$TEST_LOG.started"; sleep 20' >"$TEST_LOG.install"
"$ROOT/bin/reynard-software-progress" --foreground install claude &
runner=$!
until [[ -e $TEST_LOG.started ]] && grep -Fq install.title "$TEST_LOG"; do sleep 0.05; done
"$ROOT/bin/reynard-software-progress" --foreground install two &
queued=$!
wait-for-log install.waiting || fail "second install waits"
kill "$queued"
status=0
wait "$queued" || status=$?
(( status == 130 )) || fail "a queued install cancels independently" "$status"
kill -0 "$runner" || fail "the active install keeps running"
[[ $(<"$TEST_LOG.dismissed") == "-q notifications dismissId 7" ]] || fail "queued card dismissed"
: >"$TEST_LOG.dismissed"
kill "$runner"
status=0
wait "$runner" || status=$?
[[ $status == 130 && $(<"$TEST_LOG.dismissed") == "-q notifications dismissId 7" ]] ||
  fail "cancelling takes the card away" "$status"
pass "cancelling an install takes its card away"

"$ROOT/bin/reynard-software-progress" install vpn
[[ $(<"$TEST_LOG.terminal") == "reynard-software install vpn" ]] || fail "an install with questions gets a terminal"
pass "an install with questions gets a terminal"

# Removals run behind the same card, terminal entries included.
: >"$TEST_LOG"
rm -f "$TEST_LOG.terminal"
echo 'echo "$*" >"$TEST_LOG.ran"' >"$TEST_LOG.install"
"$ROOT/bin/reynard-software-progress" --foreground remove vpn
[[ $(<"$TEST_LOG.ran") == "remove vpn" ]] || fail "a removal removes" "$(<"$TEST_LOG.ran")"
[[ $(head -n 1 "$TEST_LOG") == *"|remove.title VPN|" && $(tail -n 1 "$TEST_LOG") == *"|remove.done VPN|" ]] ||
  fail "a removal says what it does and when it is done" "$(<"$TEST_LOG")"
! grep -Fq -- '--progress' "$TEST_LOG" || fail "a removal draws no progress bar" "$(<"$TEST_LOG")"
printf '#!/bin/bash\nshift 3; exec "$@"\n' >"$tmp/bin/uwsm-app"
printf '#!/bin/bash\nexec "$@"\n' >"$tmp/bin/setsid"
chmod +x "$tmp/bin/uwsm-app" "$tmp/bin/setsid"
"$ROOT/bin/reynard-software-progress" remove vpn
[[ ! -e $TEST_LOG.terminal ]] || fail "only installing needs the terminal an entry asks for"
pass "a removal runs without a terminal, whatever installing takes"

: >"$TEST_LOG"
"$ROOT/bin/reynard-software-progress" --quiet remove vpn
grep -Fq 'remove.title VPN' "$TEST_LOG" || fail "a quiet job still shows progress"
if grep -Fq 'remove.done VPN' "$TEST_LOG"; then
  fail "a background job keeps --quiet when it finishes"
fi

: >"$TEST_LOG"
: >"$TEST_LOG.dismissed"
echo 'echo "error: still running"; exit 1' >"$TEST_LOG.install"
status=0
"$ROOT/bin/reynard-software-progress" --foreground remove claude || status=$?
[[ $status == 1 && $(tail -n 1 "$TEST_LOG") == *"remove.failed Claude Code|--body-text|error: still running|"*"|remove|claude|"*"reynard-software remove claude|" ]] ||
  fail "a failed removal says why and can be tried again" "$(tail -n 1 "$TEST_LOG")"
echo 'exit 130' >"$TEST_LOG.install"
status=0
"$ROOT/bin/reynard-software-progress" --foreground remove claude || status=$?
[[ $status == 130 && $(<"$TEST_LOG.dismissed") == "-q notifications dismissId 7" && $(tail -n 1 "$TEST_LOG") == *"remove.title"* ]] ||
  fail "closing the password prompt is no failure" "$(tail -n 1 "$TEST_LOG")"
pass "a removal says why it failed, and a cancelled one says nothing"

: >"$TEST_LOG"
mkdir "$tmp/left"
head -c 25000000 /dev/zero >"$tmp/left/save"
echo "$tmp/left" >"$TEST_LOG.data"
echo 'echo "$*" >"$TEST_LOG.ran"' >"$TEST_LOG.install"
follow_op() { "$ROOT/bin/reynard-software-progress" --foreground "$@"; }
follow_op remove blender
[[ $(tail -n 1 "$TEST_LOG") == *"remove.done Blender|--sticky|--body-text|remove.dataLeft 25 MB|--action|remove.deleteData|$ROOT/bin/reynard-software-progress|delete-data|blender|" ]] ||
  fail "a removal offers to delete the data it kept" "$(tail -n 1 "$TEST_LOG")"
[[ $(<"$TEST_LOG.ran") == "remove blender" && -e $tmp/left/save ]] || fail "a removal deletes no data itself"
follow_op delete-data blender
[[ $(<"$TEST_LOG.ran") == "delete-data blender" && $(tail -n 1 "$TEST_LOG") == *"|remove.dataDone Blender|" ]] ||
  fail "the button deletes the data and says so" "$(tail -n 1 "$TEST_LOG")"
pass "a removal keeps the data, with a button that deletes it"

"$ROOT/bin/reynard-software-progress" --terminal remove blender
[[ $(<"$TEST_LOG.terminal") == "reynard-software remove blender" ]] || fail "--terminal opens a terminal"
pass "--terminal runs anything in a terminal"

: >"$TEST_LOG"
follow_op remove org.example.Mine "My App"
[[ $(<"$TEST_LOG.ran") == "remove org.example.Mine" && $(tail -n 1 "$TEST_LOG") == *"remove.done My App|"*"|delete-data|org.example.Mine|My App|" ]] ||
  fail "a Flatpak outside the catalog is removed by its app id" "$(tail -n 1 "$TEST_LOG")"
! follow_op install org.example.Mine 2>/dev/null || fail "only the catalog installs"
pass "a Flatpak outside the catalog is removed under the name it is given"

# Whichever row the menu's answer is, by its number.
cat >"$tmp/bin/reynard-menu-select" <<'SH'
#!/bin/bash
echo "$1" >>"$TEST_LOG.asked"
pick=$(<"$TEST_LOG.pick")
(( pick )) && { row=${@:pick+1:1}; printf '%s\n' "${row#*$'\t'}"; }
SH
printf '#!/bin/bash\necho "$EDITION"\n' >"$tmp/bin/reynard-update-image-current"
printf '#!/bin/bash\necho "${*: -1}" >>"$TEST_LOG.started"\n' >"$tmp/bin/uwsm-app"
printf '#!/bin/bash\nexit 1\n' >"$tmp/bin/reynard-software"
printf '#!/bin/bash\nexec "$@"\n' >"$tmp/bin/setsid"
chmod +x "$tmp/bin"/*

# edition, pick, what to install; prints what was asked, started and run in a terminal.
answer() {
  rm -f "$TEST_LOG".{asked,started,terminal}
  echo "$2" >"$TEST_LOG.pick"
  EDITION=$1 "$ROOT/bin/reynard-software-progress" install "$3"
  for ((i = 0; i < 40; i++)); do
    [[ $3 == "chat" && $2 == 1 && $(wc -l <"$TEST_LOG.started") != 2 ]] || break
    sleep 0.05
  done
  echo "$(cat "$TEST_LOG.asked" 2>/dev/null)|$(sort "$TEST_LOG.started" 2>/dev/null | paste -sd,)|$(cat "$TEST_LOG.terminal" 2>/dev/null)"
}
assert_answer() {
  local got
  got=$(answer "$2" "$3" "$4" 2>/dev/null)
  [[ $got == "$5" ]] || fail "$1" "$got"
}
assert_answer "another edition is offered" sx 1 game "Game||reynard-update-image-switch gx"
assert_answer "it can be installed anyway" sx 2 game "Game|game|"
assert_answer "leaving the question installs nothing" sx 0 game "Game||"
assert_answer "the edition that has it built in isn't asked" gx 1 game "|game|"
assert_answer "an image that is no edition isn't asked" unknown 1 game "|game|"
assert_answer "what it works with is installed along with it" sx 1 chat "Chat|chat,one|"
assert_answer "it can be installed alone" sx 2 chat "Chat|chat|"
pass "an install asks about another edition, or what it works with, first"
