#!/bin/bash

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/config" XDG_DATA_HOME="$test_tmp/data" XDG_RUNTIME_DIR="$test_tmp/run"
export REYNARD_PATH="$ROOT" DICTATION_LOG="$test_tmp/calls"
mkdir -p "$test_tmp/bin" "$HOME" "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME/reynard"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH"

cat >"$test_tmp/bin/voxtype" <<'SH'
#!/bin/bash
if [[ $1 == "--version" ]]; then echo "voxtype ${VOXTYPE_VERSION:-2.0.0}"; exit 0; fi
# Its own config is Voxtype's to read and change.
if [[ $1 == "-c" && $3 == "config" ]]; then exec /usr/bin/voxtype "$@"; fi
printf 'voxtype %s\n' "$*" >>"$DICTATION_LOG"
if [[ $* == *" meeting import "* ]]; then
  folder=$(sed -n 's/^storage_path = "\(.*\)"$/\1/p' "$3")/one
  mkdir -p "$folder"
  printf '{"segments":%s}' "$SEGMENTS" >"$folder/transcript.json"
  echo '{"event":"progress","position_ms":5000,"duration_ms":10000}'
fi
if [[ $1 == "status" ]]; then
  if [[ -e $DICTATION_LOG.started ]]; then echo idle; else echo "${VOXTYPE_STATUS:-idle}"; fi
fi
SH
cat >"$test_tmp/bin/systemctl" <<'SH'
#!/bin/bash
printf 'systemctl %s\n' "$*" >>"$DICTATION_LOG"
if (( ${SERVICE_EXIT:-0} == 0 )); then : >"$DICTATION_LOG.started"; fi
exit "${SERVICE_EXIT:-0}"
SH
cat >"$test_tmp/bin/curl" <<'SH'
#!/bin/bash
while (( $# > 0 )); do
  [[ $1 == "-o" ]] && file=$2
  shift
done
printf '%s' "$DOWNLOAD" >"$file"
exit "${DOWNLOAD_EXIT:-0}"
SH
for command in reynard-notification-send reynard-restart-hyprctl; do
  printf '#!/bin/bash\nprintf "%%s\\n" "%s $*" >>"$DICTATION_LOG"\n' "$command" >"$test_tmp/bin/$command"
done
printf '#!/bin/bash\n' >"$test_tmp/bin/sleep"
chmod +x "$test_tmp/bin/"*

calls() {
  : >"$DICTATION_LOG"
  rm -f "$DICTATION_LOG.started"
  "$@"
}

for action in start stop toggle; do
  calls reynard dictation "$action"
  [[ $(<"$DICTATION_LOG") == $'voxtype status\nvoxtype record '"$action" ]] || fail "dictation $action records" "$(<"$DICTATION_LOG")"
done
VOXTYPE_STATUS=stopped calls reynard-dictation toggle
[[ $(<"$DICTATION_LOG") == $'voxtype status\nsystemctl --user start voxtype.service\nvoxtype status\nvoxtype status\nvoxtype record toggle' ]] ||
  fail "dictation starts a stopped daemon first" "$(<"$DICTATION_LOG")"
if SERVICE_EXIT=1 VOXTYPE_STATUS=stopped calls reynard-dictation toggle; then fail "a daemon that won't start fails dictation"; fi
grep -q "reynard-notification-send Dictation unavailable" "$DICTATION_LOG" || fail "a daemon that won't start is announced" "$(<"$DICTATION_LOG")"
pass "dictation records, and starts a stopped daemon or says why it can't"

calls reynard-toggle-dictation
grep -qx "voxtype record cancel" "$DICTATION_LOG" && grep -qx "systemctl --user stop voxtype.service" "$DICTATION_LOG" && grep -q reynard-restart-hyprctl "$DICTATION_LOG" ||
  fail "turning dictation off stops the daemon and frees its keys" "$(<"$DICTATION_LOG")"
if calls reynard-dictation start 2>/dev/null; then fail "dictation that is off doesn't record"; fi
[[ ! -s $DICTATION_LOG ]] || fail "dictation that is off doesn't start the daemon" "$(<"$DICTATION_LOG")"
calls reynard-toggle-dictation
grep -qx "systemctl --user start voxtype.service" "$DICTATION_LOG" || fail "turning dictation on starts the daemon" "$(<"$DICTATION_LOG")"
calls reynard-dictation start
pass "dictation turns off completely and comes back"

# The tiers as shipped, with models small enough to make up here.
fixture="$test_tmp/reynard"
mkdir -p "$fixture/default/voxtype"
sum=$(printf model | sha256sum | cut -d' ' -f1)
jq --arg sum "$sum" 'map_values(.sha256 = $sum | .bytes = 5 | .file = "test-" + .file)' \
  "$ROOT/default/voxtype/tiers.json" >"$fixture/default/voxtype/tiers.json"
export REYNARD_PATH="$fixture"
models="$XDG_DATA_HOME/voxtype/models"

[[ $(reynard-dictation-model) == "medium" ]] || fail "dictation starts on the Medium model"
if DOWNLOAD=mod DOWNLOAD_EXIT=56 reynard-dictation-model high 2>/dev/null; then fail "an interrupted download fails"; fi
[[ $(reynard-dictation-model) == "medium" && -n $(find "$models" -name '*.part') ]] || fail "an interrupted download keeps the model in use and what arrived"
if DOWNLOAD=wrong reynard-dictation-model high 2>/dev/null; then fail "a damaged download fails"; fi
[[ $(reynard-dictation-model) == "medium" && -z $(find "$models" -name '*.gguf' -o -name '*.part') ]] || fail "a damaged download is deleted and never used"
DOWNLOAD=model calls reynard-dictation-model high 2>/dev/null
[[ $(reynard-dictation-model) == "high" ]] && grep -qx "systemctl --user try-restart voxtype.service" "$DICTATION_LOG" || fail "a finished download is put to use"
if VOXTYPE_VERSION=1.4.1 DOWNLOAD=model reynard-dictation-model max 2>/dev/null; then fail "Max is refused on a Voxtype that can't run it"; fi
[[ $(reynard-dictation-model) == "high" ]] || fail "a refused model leaves the choice alone"
pass "a model is used only once it arrived whole and Voxtype can run it"

personal="$XDG_CONFIG_HOME/voxtype/config.toml"
mkdir -p "${personal%/*}"
cp "$ROOT/default/voxtype/config.toml" "$personal"
printf '\n[parakeet]\nmodel = "mine"\n' >>"$personal"
config="$XDG_RUNTIME_DIR/voxtype/config.toml"
read_config() {
  python3 -c 'import sys, tomllib; c = tomllib.load(open(sys.argv[1], "rb")); e = c[c["engine"]]; print(c["engine"], e["model"].split("/")[-1], e.get("language", "-"), c["audio"]["max_duration_secs"])' "$config"
}
calls reynard-dictation-daemon
[[ $(<"$DICTATION_LOG") == "voxtype -q -c $config daemon" ]] || fail "the daemon runs on the config made for it" "$(<"$DICTATION_LOG")"
[[ $(read_config) == "parakeet test-parakeet-ultra-Q4_K_M.gguf - 300" ]] || fail "the chosen model replaces the config's and the rest stays" "$(read_config)"
backend_used() {
  reynard-dictation-daemon
  python3 -c 'import sys, tomllib; c = tomllib.load(open(sys.argv[1], "rb")); print(c[c["engine"]]["gguf_backend"])' "$config"
}
[[ $(backend_used) == "cpu" ]] || fail "dictation runs on the processor until told otherwise"
calls reynard-dictation-device gpu
grep -qx "systemctl --user try-restart voxtype.service" "$DICTATION_LOG" && [[ $(backend_used) == "auto" ]] || fail "a chosen graphics card is used"
printf model >"$models/$(jq -r .medium.file "$fixture/default/voxtype/tiers.json")"
reynard-dictation-model medium
[[ $(backend_used) == "cpu" ]] || fail "Medium, which has no graphics card support, stays on the processor"
DOWNLOAD=model reynard-dictation-model max 2>/dev/null
LC_ALL=de_DE.UTF-8 reynard-dictation-daemon
[[ $(read_config) == "cohere test-cohere-transcribe-2.0-Q8_0.gguf de 300" ]] || fail "Max starts on the system's language" "$(read_config)"
LC_ALL=hi_IN.UTF-8 reynard-dictation-daemon
[[ $(read_config) == *" en 300" ]] || fail "Max starts on English for a language it lacks" "$(read_config)"
rm "$models/test-cohere-transcribe-2.0-Q8_0.gguf"
reynard-dictation-daemon
[[ $(read_config) == "gguf test-parakeet-tdt_ctc-110m-Q8_0.gguf en 300" ]] || fail "a model whose file is gone gives way to Medium" "$(read_config)"
reynard-dictation-model --remove high
reynard-dictation-model --remove max
if reynard-dictation-model --remove medium 2>/dev/null; then fail "the included model is not removed"; fi
[[ $(reynard-dictation-model) == "medium" && -z $(find "$models" -name '*ultra*' -o -name '*cohere*') ]] || fail "removing the model in use goes back to Medium"
pass "the daemon runs the chosen model on top of the config that applies"

[[ $(reynard-dictation-music) == "pause" ]] || fail "music pauses while dictating until told otherwise"
sed -i 's/^pause_media = true/pause_media = false/' "$personal"
personal_before=$(<"$personal")
[[ $(reynard-dictation-music) == "keep" ]] || fail "a personal Voxtype config decides about music until something is chosen"
reynard-dictation-music lower
[[ $(reynard-dictation-music) == "lower" ]] || fail "the choice about music goes over the config"
reynard-dictation-words add "  Zoë   O'Neil "
reynard-dictation-words add Hyprland
reynard-dictation-words add Hyprland 'hyper "land". \o/'
words_used() {
  reynard-dictation-daemon
  python3 -c 'import json, sys, tomllib; c = tomllib.load(open(sys.argv[1], "rb")); print(json.load(open(c["vocabulary"]["terms_file"])), c["text"]["replacements"])' "$config"
}
used="[\"Zoë O'Neil\", 'Hyprland'] {'hyper \"land\". \\\\o/': 'Hyprland'}"
[[ $(words_used) == "$used" ]] || fail "the words, each once, and what they replace reach Voxtype" "$(words_used)"
reynard-dictation-model custom
[[ $(words_used) == "$used" ]] || fail "a model chosen in Voxtype gets the words too" "$(words_used)"
[[ $(<"$personal") == "$personal_before" ]] || fail "the personal config is left alone"
reynard-dictation-words remove "Zoë O'Neil"
[[ $(reynard-dictation-words) == 'Hyprland (heard as hyper "land". \o/)' ]] || fail "a word can be removed" "$(reynard-dictation-words)"
printf '[broken' >"$XDG_CONFIG_HOME/reynard/dictation-words.json"
if reynard-dictation-words add More 2>/dev/null; then fail "a list that can't be read is not written over"; fi
[[ $(<"$XDG_CONFIG_HOME/reynard/dictation-words.json") == "[broken" ]] || fail "a list that can't be read is kept"
calls reynard-dictation-daemon 2>/dev/null
grep -qx "voxtype -q -c $config daemon" "$DICTATION_LOG" || fail "dictation still starts with a list that can't be read" "$(<"$DICTATION_LOG")"
export REYNARD_PATH="$ROOT"
pass "names, words and the choice about music reach the daemon"

printf 'XKBLAYOUT=us\n' >"$XDG_CONFIG_HOME/reynard/keyboard-layouts"
bound_keys() {
  lua - <<'LUA'
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
o = {
  tiny = function() return false end,
  cmd_missing = function() return os.getenv("NO_VOXTYPE") ~= nil end,
  bind = function(keys, _, command) print(keys, command) end,
  bind_hold = function(keys, _, press, _, release) print(keys, press, release) end,
}
dofile(os.getenv("ROOT") .. "/default/hypr/bindings/dictation.lua")
LUA
}
[[ $(bound_keys) == $'ALT + SPACE\treynard-dictation toggle\nALT + Alt_R\treynard-dictation start\treynard-dictation stop' ]] ||
  fail "Alt + Space toggles dictation and Right Alt records while held" "$(bound_keys)"
[[ -z $(NO_VOXTYPE=1 bound_keys) ]] || fail "without Voxtype the keys stay the apps'"
reynard-toggle dictation-off on
[[ -z $(bound_keys) ]] || fail "dictation that is off leaves the keys to the apps"
reynard-toggle dictation-off off
pass "the dictation keys are bound only while dictation is on"

# Hyprland resolves binds against the first layout, so Right Alt is Alt_R when
# US leads and ISO_Level3_Shift when an AltGr layout does. Where any layout
# types with AltGr, Right Alt records only once held alone, so AltGr + 2 still
# types @. Prints each push-to-talk key, and "hold" when it waits like that.
push_to_talk() {
  printf 'XKBLAYOUT=%s\nXKBVARIANT=%s\n' "$1" "${2:-}" > "$XDG_CONFIG_HOME/reynard/keyboard-layouts"
  lua - <<'LUA'
local root = os.getenv("ROOT")
package.path = root .. "/?.lua;" .. package.path
o = {
  tiny = function() return false end,
  cmd_missing = function() return false end,
  bind = function() end,
  bind_hold = function(keys, _, _, _, _, options)
    local alone = options.long_press and options.non_consuming
    print(keys .. (alone and " hold" or ""))
  end,
}
dofile(root .. "/default/hypr/bindings/dictation.lua")
LUA
}
[[ $(push_to_talk us) == "ALT + Alt_R" ]] || fail "US keeps the instant Right Alt hold" "$(push_to_talk us)"
[[ $(push_to_talk dk) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "a leading AltGr layout holds AltGr alone to dictate" "$(push_to_talk dk)"
[[ $(push_to_talk us,se) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "AltGr behind US keeps typing @" "$(push_to_talk us,se)"
[[ $(push_to_talk us intl) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "US International keeps AltGr for typing" "$(push_to_talk us intl)"
mkdir -p "$XDG_CONFIG_HOME/fcitx5"
printf '[Groups/0/Items/0]\nName=keyboard-us\n[Groups/0/Items/1]\nName=keyboard-se\n' > "$XDG_CONFIG_HOME/fcitx5/profile"
[[ $(push_to_talk us) == $'ALT + Alt_R hold\nISO_Level3_Shift hold' ]] || fail "Fcitx Swedish keeps AltGr for typing" "$(push_to_talk us)"
rm -r "$XDG_CONFIG_HOME/fcitx5" "$XDG_CONFIG_HOME/reynard/keyboard-layouts"
pass "Right Alt records at once on US and once held alone where it is AltGr"

media="$test_tmp/a talk.mp4"
: >"$media"
rm -f "$XDG_CONFIG_HOME/reynard/dictation-words.json"
reynard-dictation-words add Hyprland "hyper land" >/dev/null 2>&1
export SEGMENTS='[
  {"start_ms": 1000, "end_ms": 3000, "text": "Hyper land & <windows>."},
  {"start_ms": 3100, "end_ms": 4000, "text": "hyper landing stays."},
  {"start_ms": 7000, "end_ms": 13000, "text": "One two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty."}
]'
[[ $(reynard-transcribe "$media") == $'Hyprland & <windows>. hyper landing stays.\n\nOne two'* ]] ||
  fail "a pause starts a paragraph, and taught words are corrected whole" "$(reynard-transcribe "$media" 2>&1)"
reynard-transcribe "$media" -o "$test_tmp/talk.srt"
subtitles=$(<"$test_tmp/talk.srt")
[[ $subtitles == $'1\n00:00:01,000 --> 00:00:03,000\nHyprland & <windows>.\n\n2\n'* && $subtitles == *"--> 00:00:13,000"* ]] || fail "subtitles keep their times" "$subtitles"
awk 'length > 42 { exit 1 } NF == 0 { lines = 0; next } ++lines > 4 { exit 1 }' "$test_tmp/talk.srt" || fail "subtitles have two short lines at most" "$subtitles"
[[ $(reynard-transcribe "$media" --format vtt) == $'WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nHyprland &amp; &lt;windows&gt;.'* ]] || fail "WebVTT keeps what is said from reading as markup"
if reynard-transcribe "$media" -o "$test_tmp/talk.srt" 2>/dev/null || [[ $(<"$test_tmp/talk.srt") != "$subtitles" ]]; then fail "a transcript that is there is never replaced"; fi
if output=$(SEGMENTS='[]' reynard-transcribe "$media" -o "$test_tmp/none.txt" 2>&1) || [[ $output != *"No speech found"* || -e $test_tmp/none.txt ]]; then fail "a file without speech says so" "$output"; fi
pass "transcribe writes text and subtitles, and keeps what is there"
