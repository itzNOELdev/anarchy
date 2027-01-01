#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

run_node_test <<'JS'
const nightlight = requireFromRoot('shell/plugins/services/nightlight/NightlightModel.js')

assertDeepEqual(nightlight.parseStatus('{"enabled":true,"temperature":3500,"warmth":3500}\n'), { temperature: 3500, warmth: 3500 }, 'nightlight reads what the command answers')
assertDeepEqual(nightlight.parseStatus('{"temperature":null,"warmth":4000}'), { temperature: null, warmth: 4000 }, 'nightlight treats an hyprsunset that is not running as unknown')
assertDeepEqual(nightlight.parseStatus(''), { temperature: null, warmth: null }, 'nightlight treats no answer as unknown')
assertEqual(nightlight.isNightlight(4000), true, 'nightlight reports warm temperatures as enabled')
assertEqual(nightlight.isNightlight(5999), true, 'nightlight reports warmer-than-identity values as enabled')
assertEqual(nightlight.isNightlight(6000), false, 'nightlight reports identity temperature as disabled')
assertEqual(nightlight.isNightlight(null), false, 'nightlight reports unknown temperature as disabled')
assertEqual(nightlight.requestedTemperature('4321.6'), 4322, 'a requested warmth is rounded to whole kelvin')
assertEqual(nightlight.requestedTemperature(6200), 6500, 'a requested warmth at or above identity turns night light off')
assertEqual(nightlight.requestedTemperature(200), 1000, 'a requested warmth is held to what hyprsunset accepts')
assertEqual(nightlight.requestedTemperature('warm'), null, 'a requested warmth that is not a number is refused')
JS

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

mkdir -p "$TMPDIR/bin"
STATE="$TMPDIR/hyprsunset-temp"
SHELL_LOG="$TMPDIR/reynard-shell-log"

cat >"$TMPDIR/bin/hyprctl" <<'SH'
#!/bin/bash

if [[ ${1:-} == "hyprsunset" && ${2:-} == "temperature" ]]; then
  if [[ -n ${3:-} ]]; then
    printf '%s\n' "$3" >"$HYPRSUNSET_STATE"
    printf 'false\n' >"$HYPRSUNSET_STATE.identity"
  else
    cat "$HYPRSUNSET_STATE" 2>/dev/null || exit 1
  fi
  exit 0
fi

if [[ ${1:-} == "hyprsunset" && ${2:-} == "identity" ]]; then
  printf 'true\n' >"$HYPRSUNSET_STATE.identity"
  exit 0
fi

exit 1
SH

cat >"$TMPDIR/bin/pgrep" <<'SH'
#!/bin/bash
exit 0
SH

cat >"$TMPDIR/bin/reynard-shell" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_SHELL_LOG"
SH

chmod +x "$TMPDIR/bin/hyprctl" "$TMPDIR/bin/pgrep" "$TMPDIR/bin/reynard-shell"

export HOME="$TMPDIR/home" XDG_STATE_HOME="$TMPDIR/state" REYNARD_PATH="$ROOT" USER="${USER:-$(id -un)}"
mkdir -p "$HOME/.config/reynard"

with_fakes() {
  PATH="$TMPDIR/bin:$ROOT/bin:$PATH" \
  HYPRSUNSET_STATE="$STATE" \
  REYNARD_SHELL_LOG="$SHELL_LOG" \
    "$@"
}

nightlight_cli() {
  with_fakes "$ROOT/bin/reynard-toggle-nightlight" "$@"
}

nightlight_status() {
  printf '%s\n' "$1" >"$STATE"
  nightlight_cli --status
}

[[ $(nightlight_status 4000 | jq -r .enabled) == "true" ]] || fail "nightlight status reports 4000K as enabled"
pass "nightlight status reports 4000K as enabled"

[[ $(nightlight_status 5999 | jq -r .enabled) == "true" ]] || fail "nightlight status reports warmer-than-identity values as enabled"
pass "nightlight status reports warmer-than-identity values as enabled"

[[ $(nightlight_status 6000 | jq -r .enabled) == "false" ]] || fail "nightlight status reports identity temperature as disabled"
pass "nightlight status reports identity temperature as disabled"

[[ $(nightlight_status 6500 | jq -r .enabled) == "false" ]] || fail "nightlight status reports daylight temperature as disabled"
pass "nightlight status reports daylight temperature as disabled"

printf '6500\n' >"$STATE"
: >"$SHELL_LOG"
nightlight_cli >/dev/null
[[ $(<"$STATE") == 4000 ]] || fail "nightlight toggle warms the screen from daylight"
pass "nightlight toggle warms the screen from daylight"

grep -Fqx -- '-q nightlight refresh' "$SHELL_LOG" || fail "nightlight toggle nudges the shell nightlight service"
pass "nightlight toggle nudges the shell nightlight service"

[[ $(<"$STATE.identity") == "false" ]] || fail "nightlight toggle leaves identity when warming the screen"
pass "nightlight toggle leaves identity when warming the screen"

nightlight_cli >/dev/null
[[ $(<"$STATE") == 6500 ]] || fail "nightlight toggle restores daylight from night light"
pass "nightlight toggle restores daylight from night light"

[[ $(<"$STATE.identity") == "true" ]] || fail "nightlight toggle resets to the identity matrix when turning off"
pass "nightlight toggle resets to the identity matrix when turning off"

# hyprsunset's own default, as the shipped identity profile starts it
printf '6000\n' >"$STATE"
nightlight_cli >/dev/null
[[ $(<"$STATE") == 4000 ]] || fail "nightlight toggle warms the screen from hyprsunset's default"
pass "nightlight toggle warms the screen from hyprsunset's default"

# hyprsunset reports its age through ps. A boot still in progress applies its
# default temperature on the first wait, overriding whatever was set before.
BOOT_PENDING="$TMPDIR/boot-pending"
printf '#!/bin/bash\n[[ $* == *etimes* ]] && echo "${HYPRSUNSET_AGE:-100}"\n' >"$TMPDIR/bin/ps"
cat >"$TMPDIR/bin/sleep" <<'SH'
#!/bin/bash
printf 'sleep %s\n' "$*" >>"$REYNARD_SHELL_LOG"
if [[ -e $BOOT_PENDING ]]; then
  rm -f "$BOOT_PENDING"
  printf '6000\n' >"$HYPRSUNSET_STATE"
fi
SH
printf '#!/bin/bash\necho 4242\n' >"$TMPDIR/bin/pgrep"
chmod +x "$TMPDIR/bin/sleep" "$TMPDIR/bin/ps" "$TMPDIR/bin/pgrep"
toggle_from_daylight() {
  printf '6500\n' >"$STATE"
  : >"$SHELL_LOG"
  BOOT_PENDING="$BOOT_PENDING" HYPRSUNSET_AGE="$1" nightlight_cli >/dev/null
}

toggle_from_daylight 100
[[ $(<"$STATE") == 4000 ]] && ! grep -q '^sleep' "$SHELL_LOG" || fail "a hyprsunset that has finished starting applies the toggle without waiting"
pass "a hyprsunset that has finished starting applies the toggle without waiting"

: >"$BOOT_PENDING"
toggle_from_daylight 1
[[ $(<"$STATE") == 4000 && ! -e $BOOT_PENDING ]] || fail "a hyprsunset still booting can't undo the toggle with its default"
pass "a hyprsunset still booting can't undo the toggle with its default"

printf '#!/bin/bash\nexit 1\n' >"$TMPDIR/bin/pgrep"
printf '#!/bin/bash\nexit 0\n' >"$TMPDIR/bin/setsid"
chmod +x "$TMPDIR/bin/setsid"
: >"$BOOT_PENDING"
toggle_from_daylight 100
[[ $(<"$STATE") == 4000 && ! -e $BOOT_PENDING ]] || fail "a freshly started hyprsunset can't undo the toggle with its default"
pass "a freshly started hyprsunset can't undo the toggle with its default"

printf '6500\n' >"$STATE"
: >"$SHELL_LOG"
for help_arg in -h --help; do
  status=0
  nightlight_cli "$help_arg" >"$TMPDIR/out" 2>"$TMPDIR/err" || status=$?
  (( status == 0 )) || fail "nightlight $help_arg exits 0" "exit $status"
  [[ $(<"$TMPDIR/out") == "Usage: reynard-toggle-nightlight [--status]" ]] ||
    fail "nightlight $help_arg prints usage to stdout" "$(<"$TMPDIR/out")"
  [[ ! -s $TMPDIR/err ]] || fail "nightlight $help_arg writes nothing to stderr" "$(<"$TMPDIR/err")"
  [[ $(<"$STATE") == "6500" && ! -s $SHELL_LOG ]] ||
    fail "nightlight $help_arg leaves state unchanged"
done
pass "nightlight -h and --help print usage without changing state"

for bad_args in "bogus" "--status bogus" "--help bogus"; do
  read -r -a args <<<"$bad_args"
  status=0
  nightlight_cli "${args[@]}" >"$TMPDIR/out" 2>"$TMPDIR/err" || status=$?
  (( status == 1 )) || fail "nightlight $bad_args exits 1" "exit $status"
  [[ ! -s $TMPDIR/out ]] || fail "nightlight $bad_args writes nothing to stdout" "$(<"$TMPDIR/out")"
  [[ $(<"$TMPDIR/err") == "Usage: reynard-toggle-nightlight [--status]" ]] ||
    fail "nightlight $bad_args prints usage to stderr" "$(<"$TMPDIR/err")"
  [[ $(<"$STATE") == "6500" && ! -s $SHELL_LOG ]] ||
    fail "nightlight $bad_args leaves state unchanged"
done
pass "nightlight rejects unsupported and trailing arguments without changing state"

# The warmth and the schedule, which the shell, Hob and Settings share.
printf '#!/bin/bash\nexit 0\n' >"$TMPDIR/bin/pkill"
# Keeps what hyprsunset would have been started with.
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"$REYNARD_SHELL_LOG.started"\n' >"$TMPDIR/bin/setsid"
printf '#!/bin/bash\necho 4242\n' >"$TMPDIR/bin/pgrep"
chmod +x "$TMPDIR/bin/pkill"
toml="$HOME/.config/reynard/shell.toml"
schedule="$XDG_STATE_HOME/reynard/nightlight/hypr/hyprsunset.conf"
nightlight() { with_fakes "$ROOT/bin/reynard-nightlight" "$@"; }

printf '[motion]\nopen = 120\n' >"$toml"
printf '6500\n' >"$STATE"
nightlight warmth 3400
[[ $(<"$STATE") == 6500 ]] || fail "choosing a warmth leaves a night light that is off alone"
nightlight_cli
[[ $(<"$STATE") == 3400 ]] || fail "turning night light on uses the warmth chosen" "$(<"$STATE")"
pass "turning night light on uses the warmth chosen"

nightlight warmth 3000
[[ $(<"$STATE") == 3000 ]] || fail "a new warmth shows at once while night light is on"
grep -qx 'open = 120' "$toml" || fail "the rest of shell.toml stays as it was"
pass "a new warmth shows at once while night light is on"

nightlight hours 21:30 06:15
[[ $(nightlight status | jq -r '[.schedule, .from, .until] | join(" ")') == "false 21:30 06:15" && ! -e $schedule ]] ||
  fail "new times don't turn the schedule on"
pass "new times don't turn the schedule on"

nightlight schedule on
[[ $(tr -s ' \n' ' ' <"$schedule") == *"time = 06:15 identity = true"*"time = 21:30 temperature = 3000"* ]] ||
  fail "the schedule is written from the times and the warmth" "$(<"$schedule")"
grep -q "XDG_CONFIG_HOME=$XDG_STATE_HOME/reynard/nightlight hyprsunset" "$SHELL_LOG.started" ||
  fail "hyprsunset is started with the schedule" "$(<"$SHELL_LOG.started")"
[[ ! -e $HOME/.config/hypr ]] || fail "the schedule never touches the user's own hyprsunset.conf"
pass "a schedule is written for hyprsunset, never into the user's own file"

nightlight warmth 2800
grep -q 'temperature = 2800' "$schedule" || fail "a new warmth reaches the schedule"
pass "a new warmth reaches the schedule"

nightlight schedule off
[[ ! -e $schedule && $(tail -n 1 "$SHELL_LOG.started") != *XDG_CONFIG_HOME* ]] || fail "turning the schedule off leaves hyprsunset to the user's file"
pass "turning the schedule off leaves hyprsunset to the user's file"

before=$(<"$toml")
for bad_args in "warmth 900" "warmth 6000" "on warm" "schedule 20:00 20:00" "schedule 24:00 07:00" "hours 20:00" "off now"; do
  read -r -a args <<<"$bad_args"
  ! nightlight "${args[@]}" >"$TMPDIR/out" 2>"$TMPDIR/err" || fail "nightlight $bad_args is refused"
  [[ $(<"$toml") == "$before" ]] || fail "nightlight $bad_args saves nothing"
done
pass "a warmth or time hyprsunset would refuse is never saved"

printf '[nightlight]\nwarmth = 99999\nfrom = "nine" # evening\n' >"$toml"
[[ $(nightlight status | jq -r '[.warmth, .from] | join(" ")') == "4000 20:00" ]] || fail "a value edited in wrongly counts as not chosen"
pass "a value edited in wrongly counts as not chosen"
