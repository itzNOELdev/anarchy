#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/state" "$tmp/data/flatpak/exports/share/icons/hicolor/"{64x64,256x256}/apps
export TEST_LOG="$tmp/log" XDG_STATE_HOME="$tmp/state" XDG_DATA_HOME="$tmp/data" ANARCHY_SOFTWARE_CATALOG="$tmp/catalog.json"
unset SSH_CONNECTION
touch "$tmp/data/flatpak/exports/share/icons/hicolor/"{64x64,256x256}/apps/org.blender.Blender.png

cat >"$tmp/catalog.json" <<'JSON'
[
  { "id": "blender", "name": "Blender", "manager": "flatpak", "ref": "org.blender.Blender" },
  { "id": "claude", "name": "Claude Code", "manager": "mise", "ref": "claude@latest" },
  { "id": "one", "name": "One", "manager": "mise", "ref": "one" },
  { "id": "two", "name": "Two", "manager": "mise", "ref": "two" },
  { "id": "vpn", "name": "VPN", "manager": "installer", "ref": "vpn", "terminal": true }
]
JSON

cat >"$tmp/bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf '%s|' "$@" >>"$TEST_LOG"
echo >>"$TEST_LOG"
echo 7
SH
printf '#!/bin/bash\ncat "$TEST_LOG.server" 2>/dev/null\n' >"$tmp/bin/busctl"
printf '#!/bin/bash\necho "$*" >>"$TEST_LOG.dismissed"\n' >"$tmp/bin/anarchy-shell"
printf '#!/bin/bash\necho "$*"\n' >"$tmp/bin/anarchy-i18n"
printf '#!/bin/bash\necho "$*" >"$TEST_LOG.terminal"\n' >"$tmp/bin/anarchy-launch-floating-terminal-with-presentation"
# Each case below writes the installer's behaviour to $TEST_LOG.install.
printf '#!/bin/bash\n[[ ! -t 0 && -t 1 ]] || { echo "error: wrong terminals"; exit 9; }\nsource "$TEST_LOG.install"\n' >"$tmp/bin/anarchy-software"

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

follow() { "$ROOT/bin/anarchy-software-progress" --foreground install "$@"; }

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
anarchy-software-note "Look in the tray"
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
[[ $result == *"--sticky|"*"install.failed Claude Code|--body-text|error: no space left|"*"install.retry|$ROOT/bin/anarchy-software-progress|install|claude|"* ]] ||
  fail "a failed install says why, stays, and can be tried again" "$result"
log=$(ls "$tmp"/state/anarchy/installs/claude-*.log)
[[ $result == *"install.log|anarchy-launch-tui|"*"|$log|"* ]] || fail "a failed install links its log" "$result"
grep -Fq 'error: no space left' "$log" || fail "the log has the output"
pass "a failed install says why, and links its log and a terminal"

# An app the installer opens keeps the PTY; the install is over all the same.
: >"$TEST_LOG"
echo 'sleep 20 & echo $! >"$TEST_LOG.pid"' >"$TEST_LOG.install"
status=0
timeout 5 "$ROOT/bin/anarchy-software-progress" --foreground install claude || status=$?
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
"$ROOT/bin/anarchy-software-progress" --foreground install claude &
runner=$!
until [[ -e $TEST_LOG.started ]] && grep -Fq install.title "$TEST_LOG"; do sleep 0.05; done
sleep 0.3
kill "$runner"
status=0
wait "$runner" || status=$?
[[ $status == 130 && $(<"$TEST_LOG.dismissed") == "-q notifications dismissId 7" ]] ||
  fail "cancelling takes the card away" "$status"
pass "cancelling an install takes its card away"

"$ROOT/bin/anarchy-software-progress" install vpn
[[ $(<"$TEST_LOG.terminal") == "anarchy-software install vpn" ]] || fail "an install with questions gets a terminal"
pass "an install with questions gets a terminal"
