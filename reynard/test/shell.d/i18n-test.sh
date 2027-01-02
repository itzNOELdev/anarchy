#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# --- Every key the code reads is in the catalogs, and every catalog key is read ---

run_node_test <<'JS'
const fs = require('fs')
const i18nDir = path.join(root, 'default/i18n')
const readJson = (rel) => JSON.parse(fs.readFileSync(path.join(i18nDir, rel), 'utf8'))

function collectKeys(dir, extensions, pattern) {
  const found = new Set()
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name)
      if (entry.isDirectory()) { if (entry.name !== '__pycache__') walk(full) }
      else if (extensions.some((ext) => entry.name.endsWith(ext))) {
        for (const match of fs.readFileSync(full, 'utf8').matchAll(pattern)) found.add(match[1])
      }
    }
  }
  walk(dir)
  return found
}

const enShell = readJson('en/shell.json')
const shellKeys = collectKeys(path.join(root, 'shell'), ['.qml', '.js'], /(?:I18n\.tn?|[^a-zA-Z_.]tn?|translator\(tr\))\("([a-z][a-zA-Z0-9]*(?:\.[a-zA-Z0-9]+)+)"/g)
assertDeepEqual(Object.keys(enShell).filter((key) => !shellKeys.has(key)), [], 'every shell catalog key is referenced')
assertDeepEqual([...shellKeys].filter((key) => !Object.hasOwn(enShell, key)), [], 'every referenced shell key exists in the catalog')

const enCli = readJson('en/cli.json')
const cliKeyPattern = /reynard-i18n (?:--count \S+ )?([a-z][a-zA-Z0-9]*(?:\.[a-zA-Z0-9]+)+)/g
const cliKeys = collectKeys(path.join(root, 'bin'), [''], cliKeyPattern)
for (const key of collectKeys(path.join(root, 'default'), ['.sh', '.hook', '.py'], cliKeyPattern)) cliKeys.add(key)
for (const key of collectKeys(path.join(root, 'etc'), ['.jsonc'], cliKeyPattern)) cliKeys.add(key)
for (const key of collectKeys(path.join(root, '..', 'spoor', 'src'), ['.rs'], cliKeyPattern)) cliKeys.add(key)
for (const key of collectKeys(path.join(root, 'bin'), ['reynard-software-progress'], /"((?:install|remove)\.[a-zA-Z]+)"/g)) cliKeys.add(key)
assertDeepEqual(Object.keys(enCli).filter((key) => !cliKeys.has(key)), [], 'every cli catalog key is referenced')
assertDeepEqual([...cliKeys].filter((key) => !Object.hasOwn(enCli, key)), [], 'every referenced cli key exists in the catalog')

const Plural = requireFromRoot('shell/Commons/Plural.js')
const files = { one: '%1 file', other: '%1 files' }
assertEqual([0, 1, 2, -1].map((n) => Plural.pick(files, n)).join('|'), '%1 files|%1 file|%1 files|%1 file', 'the shell picks the English form by count')
assertEqual(Plural.pick({ other: '%1 files' }, 1), '%1 files', 'a missing form falls back to other')
assertEqual(Plural.pick('plain', 2), 'plain', 'a plain string ignores the count')
JS

# --- reynard-i18n and reynard-region-formats behavior ---

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export REYNARD_PATH=$ROOT
export PATH="$work/stubs:$ROOT/bin:$PATH"
export XDG_CONFIG_HOME=$work/config
assert_bash_equal() {
  if [[ $1 != "$2" ]]; then
    fail "$3" "expected [$2], got [$1]"
  fi
  pass "$3"
}

battery=$(jq -r '."battery.lowBody"' "$ROOT/default/i18n/en/cli.json")
assert_bash_equal "$(reynard-i18n battery.lowBody 12)" "${battery//%1/12}" "reynard-i18n substitutes %1 and keeps a literal percent sign"
assert_bash_equal "$(reynard-i18n missing.key)" "missing.key" "reynard-i18n passes unknown keys through"
changed=$(jq -r '."region.changed"' "$ROOT/default/i18n/en/cli.json")
assert_bash_equal "$(reynard-i18n region.changed 'R&D %1')" "${changed//%1/"R&D %1"}" "reynard-i18n keeps ampersands and placeholders in arguments literal"
assert_bash_equal "$(reynard-i18n --count 1 about.days 1) | $(reynard-i18n --count 3 about.days 3) | $(reynard-i18n about.days 5)" "1 day | 3 days | 5 days" "reynard-i18n picks the plural form by count, and other without one"
if reynard-i18n --count many about.days 2>/dev/null; then
  fail "reynard-i18n rejects a non-numeric count"
else
  pass "reynard-i18n rejects a non-numeric count"
fi

# A fake Hyprland session records what the running session was handed.
mkdir -p "$work/stubs"
export SESSION_ENV_LOG=$work/session.log NOTIFY_LOG=$work/notify.log
cat >"$work/stubs/hyprctl" <<'STUB'
#!/bin/bash
[[ $1 == "eval" ]] && echo "eval $2" >>"$SESSION_ENV_LOG"
STUB
cat >"$work/stubs/reynard-restart-shell" <<'STUB'
#!/bin/bash
echo restart >>"$SESSION_ENV_LOG"
STUB
cat >"$work/stubs/reynard-notification-send" <<'STUB'
#!/bin/bash
echo "$*" >>"$NOTIFY_LOG"
STUB
chmod +x "$work/stubs/"*
export HYPRLAND_INSTANCE_SIGNATURE=test

# Formats set only the categories that say how things are written; the
# system default takes them out of the session again.
region_env=$XDG_CONFIG_HOME/uwsm/env.d/51-reynard-region
formats="LC_TIME LC_NUMERIC LC_MONETARY LC_MEASUREMENT LC_PAPER"
reynard-region-formats en-DK </dev/null
assert_bash_equal "$(grep '^export' "$region_env" | tr '\n' ' ')" "$(printf 'export %s=en_DK.UTF-8 ' $formats)" "a region sets only the format categories for the next login"
assert_bash_equal "$(grep -c 'hl.env("LC_[A-Z]*", "en_DK.UTF-8", true)' "$SESSION_ENV_LOG") $(tail -n 1 "$SESSION_ENV_LOG")" "5 restart" "a region hands the format categories to the running session"
assert_bash_equal "$(reynard-region-formats)" "en-DK" "reynard-region-formats reads the region back"
: >"$SESSION_ENV_LOG"
reynard-region-formats default </dev/null
[[ ! -e $region_env ]] && pass "the system default removes the formats" || fail "the system default removes the formats"
assert_bash_equal "$(grep -c 'hl.env("LC_[A-Z]*", "", true)' "$SESSION_ENV_LOG")" "5" "the system default clears the formats in the running session"
assert_bash_equal "$(reynard-region-formats)" "default" "reynard-region-formats reports the system default"
if reynard-region-formats en-ZZ </dev/null 2>/dev/null; then
  fail "reynard-region-formats rejects unknown codes"
else
  pass "reynard-region-formats rejects unknown codes"
fi
[[ ! -e $region_env ]] && pass "an unknown region writes nothing" || fail "an unknown region writes nothing"

# Every region's locale must be one glibc ships.
if [[ -f /usr/share/i18n/SUPPORTED ]]; then
  unsupported=""
  while read -r loc; do
    grep -qE "^${loc%.UTF-8}(\.UTF-8)? UTF-8" /usr/share/i18n/SUPPORTED || unsupported="$unsupported $loc"
  done < <(jq -r '.[].locale' "$ROOT/default/i18n/regions.json")
  assert_bash_equal "$unsupported" "" "every region locale exists in glibc SUPPORTED"
else
  skip "every region locale exists in glibc SUPPORTED"
fi
