#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# Jill's answers are written by an agent that also reads web pages and files,
# so nothing in one may reach Qt as markup, where a picture would be fetched.
run_node_test <<'JS'
const fs = require('fs')
const source = fs.readFileSync(path.join(root, 'shell/plugins/jill/Answer.js'), 'utf8').replace(/^\.pragma library\s*\n/, '')
const { parse, inline } = new Function(source + '\nreturn { parse, inline }')()

const tags = text => inline(text, '#fff').match(/<[^>]*>/g) || []
assertDeepEqual(tags('<img src="http://x/y"> ![p](http://x/y) <a href="x">z</a>'), [], 'markup and pictures in an answer are shown as text')
assertDeepEqual(tags('`<img src=x>` and **<img src=x>**'), ['<font color="#fff">', '</font>', '<b>', '</b>'], 'markup inside bold and code is shown as text too')

assertEqual(inline('**`a**b**`** x', '#fff'), '<b><font color="#fff">a**b**</font></b> x', 'bold goes around code without changing it')

const kinds = text => parse(text).map(block => block.kind)
assertDeepEqual(kinds('Hi.\n\n- Music\n- Games\n- Work\n- go\n\n## More\n1. one\n2. two\n```\na\n```'), ['text', 'names', 'title', 'list', 'code'], 'an answer is split into the blocks it is made of')
assertDeepEqual(parse('| a | b |\n|---|---|\n| 1 |').map(t => [t.columns, t.cells]), [[2, ['a', 'b', '1', '']]], 'a table row that is short is filled up')
assertDeepEqual([kinds('```\nstill being written'), kinds('| a |'), kinds('-'), kinds('')], [['code'], ['text'], ['text'], []], 'an answer half arrived still lays out')
JS

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp" XDG_CONFIG_HOME="$test_tmp/config" XDG_DATA_HOME="$test_tmp/data" REYNARD_PATH="$test_tmp/reynard" JILL_CALLS="$test_tmp/calls"
mkdir -p "$test_tmp/bin" "$REYNARD_PATH/default/jill" "$XDG_CONFIG_HOME/reynard"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH"
folder="$XDG_DATA_HOME/reynard/jill/voice"
choices="$XDG_CONFIG_HOME/reynard/jill.json"

# Each file's content is its own name, and one can be made to arrive wrong.
cat >"$test_tmp/bin/curl" <<'SH'
#!/bin/bash
url=${*: -1}
while (( $# > 0 )); do
  [[ $1 == "-o" ]] && file=$2
  shift
done
echo "$url" >>"$JILL_CALLS"
[[ $url == *"${FAIL_AT:-none}" ]] && exit 22
name=${url##*/}
[[ $name == "${DAMAGE:-none}" ]] && name=${name//[a-z]/x}
printf '%s' "$name" >"$file"
SH
printf '#!/bin/bash\n' >"$test_tmp/bin/reynard-notification-send"
chmod +x "$test_tmp/bin/"*
jq '.files |= map((.path | split("/")[-1]) as $n | . + { bytes: ($n | length) })' "$ROOT/default/jill/voice.json" >"$test_tmp/about.json"
while read -r path; do
  jq --arg path "$path" --arg sum "$(printf '%s' "${path##*/}" | sha256sum | cut -d ' ' -f 1)" '(.files[] | select(.path == $path)).sha256 = $sum' "$test_tmp/about.json" >"$test_tmp/next.json"
  mv "$test_tmp/next.json" "$test_tmp/about.json"
done < <(jq -r '.files[].path' "$test_tmp/about.json")
mv "$test_tmp/about.json" "$REYNARD_PATH/default/jill/voice.json"
echo '{ "agent": "claude" }' >"$choices"

if reynard-jill-voice ivy </dev/null 2>/dev/null || [[ -e $JILL_CALLS || -e $folder ]]; then fail "her voice is not downloaded before its license is agreed to"; fi
pass "her voice is not downloaded before its license is agreed to"

if DAMAGE=vocoder.onnx reynard-jill-voice ivy --agree 2>/dev/null || [[ -e $folder ]]; then fail "a damaged download is not used"; fi
: >"$JILL_CALLS"
reynard-jill-voice ivy --agree 2>/dev/null
[[ $(wc -l <"$JILL_CALLS") == 1 && $(<"$folder/onnx/vocoder.onnx") == "vocoder.onnx" ]] || fail "the next try fetches only what was damaged" "$(<"$JILL_CALLS")"
pass "a damaged download is not used, and the next try fetches only that part"

reynard-jill-voice --speak always
[[ $(jq -c . "$choices") == '{"agent":"claude","voice":"ivy","speak":"always"}' ]] || fail "choosing a voice keeps her other choices" "$(<"$choices")"
if reynard-jill-voice ../x --agree 2>/dev/null; then fail "only her own voices can be chosen"; fi
pass "choosing a voice keeps her other choices"
