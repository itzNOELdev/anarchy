#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command jq

osd_bin="$ROOT/bin/anarchy-osd"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin"

cat >"$work/bin/anarchy-shell" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >"$SHELL_CALL"
SH
chmod +x "$work/bin/anarchy-shell"

run_osd() {
  rm -f "$work/shell.call" "$work/stderr"
  set +e
  PATH="$work/bin:$PATH" SHELL_CALL="$work/shell.call" "$osd_bin" "$@" 2>"$work/stderr"
  osd_rc=$?
  set -e
}

# Valid values: negative clamps to 0, decimals truncate, leading zeros strip,
# and boosted (>100) / huge values pass through without arithmetic overflow.
expect_progress() {
  local raw="$1" expected="$2" payload actual has_progress_text
  run_osd -p "$raw" -d 3000
  ((osd_rc == 0)) || fail "anarchy-osd -p '$raw' exited $osd_rc" "$(cat "$work/stderr")"
  payload=$(sed -n 's/^-q osd show //p' "$work/shell.call")
  actual=$(jq -r '.value' <<<"$payload")
  [[ $actual == "$expected" ]] || fail "anarchy-osd -p '$raw' value" "expected: $expected"$'\n'"actual:   $actual"
  has_progress_text=$(jq -r 'has("progressText")' <<<"$payload")
  [[ $has_progress_text == "false" ]] || fail "anarchy-osd -p '$raw' omits dead progressText" "payload: $payload"
  pass "anarchy-osd -p '$raw' sends value '$expected' without progressText"
}

expect_progress "0" "0"
expect_progress "50" "50"
expect_progress "08" "8"
expect_progress "09" "9"
expect_progress "50.7" "50"
expect_progress "-1" "0"
expect_progress "-0.5" "0"
expect_progress "125" "125"
expect_progress "150" "150"
expect_progress "9223372036854775808" "9223372036854775808"

# Invalid progress values are rejected with no IPC call.
expect_invalid() {
  local raw="$1" err
  run_osd -p "$raw" -d 3000
  ((osd_rc == 1)) || fail "anarchy-osd -p '$raw' exits 1" "actual exit: $osd_rc"
  [[ ! -e "$work/shell.call" ]] || fail "anarchy-osd -p '$raw' skips anarchy-shell"
  err=$(cat "$work/stderr")
  [[ $err == "Invalid progress value: $raw" ]] || fail "anarchy-osd -p '$raw' stderr" "expected: Invalid progress value: $raw"$'\n'"actual:   $err"
  pass "anarchy-osd -p '$raw' rejected"
}

expect_invalid "abc"
expect_invalid ""
expect_invalid " 50"
expect_invalid "+50"
expect_invalid "1e2"

run_node_test <<'JS'
const OsdModel = requireFromRoot('shell/plugins/osd/OsdModel.js')

const neg = OsdModel.stateForShow('', '', '-1', '100', '3000')
assertEqual(neg.hasProgress, true, 'negative hasProgress')
assertEqual(neg.value, 0, 'negative bar value clamps to 0')
assertEqual(neg.message, '0%', 'negative label clamps to 0%')

const boosted = OsdModel.stateForShow('volume-high', '', '125', '100', '3000')
assertEqual(boosted.hasProgress, true, 'boosted hasProgress')
assertEqual(boosted.value, 100, 'boosted bar value clamps to maxValue')
assertEqual(boosted.message, '125%', 'boosted label keeps >100%')

const localized = OsdModel.stateForShow('brightness', '', '42', '100', '1500', v => `[${v}]`)
assertEqual(localized.value, 42, 'localized bar value')
assertEqual(localized.message, '[42]%', 'localized label uses fmt')

const scaled = OsdModel.stateForShow('brightness', '', '1', '2', '1200')
assertEqual(scaled.value, 1, 'scaled bar value')
assertEqual(scaled.message, '50%', 'scaled label derives percent from maxValue')

const msg = OsdModel.stateForShow('volume-high', 'Muted', '50', '100', '1200')
assertEqual(msg.hasProgress, false, 'explicit message disables progress')
assertEqual(msg.message, 'Muted', 'explicit message preserved')
JS

run_node_test <<'JS'
const dictation = require(path.join(root, 'shell/plugins/osd/DictationModel.js'))

assertEqual(dictation.stateFrom('streaming\n'), 'recording', 'live dictation shows as recording')
assertEqual(dictation.stateFrom('stopped'), 'idle', 'a stopped daemon shows nothing')
assertEqual(dictation.parse('{"started_at_ms":'), null, 'a half-written file is no session')

assertDeepEqual(dictation.timing(0, 300, 65000), { ending: false, clock: '1:05' }, 'the clock counts up')
assertDeepEqual(dictation.timing(0, 300, 291500), { ending: true, clock: '0:09' }, 'it counts down near the limit')
assertDeepEqual(dictation.timing(0, 0, 900000), { ending: false, clock: '15:00' }, 'and only up without a limit')

const ended = (outcome, more) => dictation.resultFor({ outcome, at_ms: 10000, suppressed: false, limit_reached: false, ...more }, 10500)
assertEqual(ended('ok'), '', 'text that was typed needs no word')
assertEqual(ended('ok', { limit_reached: true }), 'limit', 'a dictation cut off by the limit says so')
assertEqual(ended('cancelled'), '', 'nor does one the user cancelled')
assertEqual(ended('copied_password_field'), 'copied', 'text kept from a password field is said to be on the clipboard')
assertEqual(ended('error', { suppressed: true }), '', 'one asked to stay off screen stays off')
assertEqual(ended('error', { at_ms: 1000 }), '', 'an outcome from before the shell started is not news')

// A soft voice fills the bars as a strong one does; a quiet room doesn't.
let reference = 0
for (const peak of [0.05, 0.12, 0.08]) reference = dictation.referenceFor(reference, peak)
assert(dictation.barFor(0.12, reference) > 0.9, 'a soft voice still reaches the top')
assert(dictation.barFor(0.004, dictation.referenceFor(0, 0.004)) < 0.1, 'room noise stays flat')

// Bars arrive unevenly, in bursts of up to three. The wave moves on all the same.
let travelled = 0, arrived = 0, slowest = Infinity, fastest = 0
for (let frame = 1; frame <= 240 * 6; frame++) {
  if (frame % 36 === 0) arrived += 3
  const before = travelled
  travelled = dictation.glide(travelled, arrived, 1 / 240)
  if (frame <= 240 * 3) continue
  slowest = Math.min(slowest, (travelled - before) * 240)
  fastest = Math.max(fastest, (travelled - before) * 240)
}
assert(slowest > 12 && fastest < 28, 'the wave neither stalls nor leaps', `${slowest} to ${fastest} bars a second`)
JS
pass "dictation shows what the daemon reports"
