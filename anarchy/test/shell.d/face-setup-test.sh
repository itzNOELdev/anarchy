#!/bin/bash

# Setting up Face Unlock: what the full-screen setup asks its helper and makes
# of the answers, and what `anarchy security face` does with them. A script
# stands in for the helper, which has tests of its own under mask/.

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_quickshell "face setup test"

qml_fixture_scratch
export ANARCHY_TEST_FACE="$QML_FIXTURE_TMP/face"
mkdir -p "$ANARCHY_TEST_FACE"
cat >"$ANARCHY_TEST_FACE/helper" <<'SH'
#!/bin/bash
# Prints the file named after what is asked, then waits to be stopped where
# that file ends in "wait".
cd "$ANARCHY_TEST_FACE" || exit 1
IFS= read -r asked
echo "$asked" >>asked
name=$(jq -r .do <<<"$asked")
trap 'echo "stopped $name" >>asked; exit' TERM
while IFS= read -r line; do
  if [[ $line == "wait" ]]; then
    while :; do sleep 0.05; done
  fi
  echo "$line"
done <"$name"
SH
chmod +x "$ANARCHY_TEST_FACE/helper"

says() {
  local name=$1
  shift
  if (($#)); then
    printf '%s\n' "$@" >"$ANARCHY_TEST_FACE/$name"
  else
    : >"$ANARCHY_TEST_FACE/$name"
  fi
}

: >"$ANARCHY_TEST_FACE/asked"
run_qml_fixture face-setup "setup asks for the password, learns, tries once, and stops the camera when closed" Ui Commons

run_node_test <<'JS'
const model = require(`${root}/shell/plugins/panels/face/SetupModel.js`)

assert(model.ring('01').length === 24 && model.ring('01')[1] === 1 && model.ring(null).every(p => p === 0), 'the ring always has all its parts')
for (const odd of [null, [], ['x', {}], [NaN, Infinity], [1e9, -1e9]]) {
  const { yaw, pitch } = model.pose(odd)
  assert(Math.abs(yaw) <= 0.55 && Math.abs(pitch) <= 0.34, `the head stays on for ${JSON.stringify(odd)}`)
}
assert(model.newName([], 'Usual', 'Look %1') === 'Usual', 'the first look is the usual one')
assert(model.newName(['Usual', 'Look 2'], 'Usual', 'Look %1') === 'Look 3', 'a name that is taken is not used again')
assert(model.newName(['Usual', 'Look 3'], 'Usual', 'Look %1') === 'Look 2', 'a freed name is')
const three = { state: 'is', looks: ['a', 'b', 'c'], best: { infrared: false } }
assert(model.obstacle(three, true) === 'too-many' && model.obstacle(three, false) === '', 'three looks leave no room for another, but can be replaced')
assert(model.obstacle({ state: 'is', looks: [] }, false) === 'camera-missing', 'no camera, no setup')
assert(model.obstacle(null, false) === 'broken', 'no answer is said')
pass('setup makes sense of what it is told')
JS

# The command, on a copy that asks the stand-in, with a password typed for it.
bin="$QML_FIXTURE_TMP/bin"
mkdir -p "$bin"
sed "s|^helper=.*|helper=$ANARCHY_TEST_FACE/helper|" "$ANARCHY_PATH/bin/anarchy-security-face" >"$bin/face"
printf '#!/bin/bash\n[[ $1 == "confirm" ]] && exit "${ANARCHY_TEST_NO:-0}"\nprintf "%%s\\n" "${ANARCHY_TEST_PASSWORD:-}"\n' >"$bin/gum"
chmod +x "$bin/face" "$bin/gum"
face() { PATH="$bin:$PATH" "$bin/face" "$@"; }
asked() { tail -n 1 "$ANARCHY_TEST_FACE/asked"; }

export ANARCHY_TEST_PASSWORD="it's \"a\" \\ {pass}"
says switch '{"state":"done"}'
face on prompts || fail "a use can be switched on"
[[ $(asked | jq -r '"\(.do) \(.for) \(.on) \(.password)"') == "switch prompt true $ANARCHY_TEST_PASSWORD" ]] || fail "the password arrives as it was typed" "$(asked)"
face off sudo || fail "a use can be switched off"
[[ $(asked | jq -r '"\(.for) \(.on) \(has("password"))"') == "sudo false false" ]] || fail "switching off asks for no password" "$(asked)"

says switch '{"state":"not","why":"needs-poker"}'
if output=$(face on sudo 2>&1); then fail "what is turned down fails"; fi
[[ $output == *"poker on"* ]] || fail "it says what to do about it" "$output"
: >"$ANARCHY_TEST_FACE/asked"
if ANARCHY_TEST_NO=1 face poker on >/dev/null; then fail "keeping Poker Face off is not a success"; fi
[[ ! -s $ANARCHY_TEST_FACE/asked ]] || fail "Poker Face stays off unless it is agreed to"
if face on everything 2>/dev/null; then fail "an unknown use is refused"; fi
pass "the command passes on what is typed, and says why not"

for active in '{"state":"ready"}' '{"state":"not","why":"lid-closed"}' '{"state":"not","why":"locked-out"}'; do
  says ready "$active"
  face --active || fail "a face is learned, whatever is in its way" "$active"
done
for inactive in '{"state":"not","why":"off"}' '{"state":"not","why":"broken"}' ''; do
  says ready "$inactive"
  if face --active; then fail "no face is learned" "$inactive"; fi
done
pass "whether a face is learned doesn't depend on whether it could look now"
