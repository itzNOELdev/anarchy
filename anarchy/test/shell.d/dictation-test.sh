#!/bin/bash

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT
export HOME="$test_tmp/home" XDG_CONFIG_HOME="$test_tmp/config" XDG_DATA_HOME="$test_tmp/data" XDG_RUNTIME_DIR="$test_tmp/run"
export ANARCHY_PATH="$ROOT" DICTATION_LOG="$test_tmp/calls"
mkdir -p "$test_tmp/bin" "$HOME" "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME/anarchy"
export PATH="$test_tmp/bin:$ROOT/bin:$PATH"

cat >"$test_tmp/bin/voxtype" <<'SH'
#!/bin/bash
if [[ $1 == "--version" ]]; then echo "voxtype ${VOXTYPE_VERSION:-1.4.3}"; exit 0; fi
printf 'voxtype %s\n' "$*" >>"$DICTATION_LOG"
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
for command in anarchy-notification-send anarchy-restart-hyprctl; do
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
  calls anarchy dictation "$action"
  [[ $(<"$DICTATION_LOG") == $'voxtype status\nvoxtype record '"$action" ]] || fail "dictation $action records" "$(<"$DICTATION_LOG")"
done
VOXTYPE_STATUS=stopped calls anarchy-dictation toggle
[[ $(<"$DICTATION_LOG") == $'voxtype status\nsystemctl --user start voxtype.service\nvoxtype status\nvoxtype status\nvoxtype record toggle' ]] ||
  fail "dictation starts a stopped daemon first" "$(<"$DICTATION_LOG")"
if SERVICE_EXIT=1 VOXTYPE_STATUS=stopped calls anarchy-dictation toggle; then fail "a daemon that won't start fails dictation"; fi
grep -q "anarchy-notification-send Dictation unavailable" "$DICTATION_LOG" || fail "a daemon that won't start is announced" "$(<"$DICTATION_LOG")"
pass "dictation records, and starts a stopped daemon or says why it can't"

calls anarchy-toggle-dictation
grep -qx "voxtype record cancel" "$DICTATION_LOG" && grep -qx "systemctl --user stop voxtype.service" "$DICTATION_LOG" && grep -q anarchy-restart-hyprctl "$DICTATION_LOG" ||
  fail "turning dictation off stops the daemon and frees its keys" "$(<"$DICTATION_LOG")"
if calls anarchy-dictation start 2>/dev/null; then fail "dictation that is off doesn't record"; fi
[[ ! -s $DICTATION_LOG ]] || fail "dictation that is off doesn't start the daemon" "$(<"$DICTATION_LOG")"
calls anarchy-toggle-dictation
grep -qx "systemctl --user start voxtype.service" "$DICTATION_LOG" || fail "turning dictation on starts the daemon" "$(<"$DICTATION_LOG")"
calls anarchy-dictation start
pass "dictation turns off completely and comes back"

# The tiers as shipped, with models small enough to make up here.
fixture="$test_tmp/anarchy"
mkdir -p "$fixture/default/voxtype"
sum=$(printf model | sha256sum | cut -d' ' -f1)
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >"$DICTATION_LOG"\n' >"$test_tmp/daemon"
chmod +x "$test_tmp/daemon"
jq --arg sum "$sum" --arg daemon "$test_tmp/daemon" 'map_values(.sha256 = $sum | .bytes = 5 | .binary = $daemon | .file = "test-" + .file)' \
  "$ROOT/default/voxtype/tiers.json" >"$fixture/default/voxtype/tiers.json"
export ANARCHY_PATH="$fixture"
models="$XDG_DATA_HOME/voxtype/models"

[[ $(anarchy-dictation-model) == "light" ]] || fail "dictation starts on the Light model"
if DOWNLOAD=mod DOWNLOAD_EXIT=56 anarchy-dictation-model high 2>/dev/null; then fail "an interrupted download fails"; fi
[[ $(anarchy-dictation-model) == "light" && -n $(find "$models" -name '*.part') ]] || fail "an interrupted download keeps the model in use and what arrived"
if DOWNLOAD=wrong anarchy-dictation-model high 2>/dev/null; then fail "a damaged download fails"; fi
[[ $(anarchy-dictation-model) == "light" && -z $(find "$models" -name '*.gguf' -o -name '*.part') ]] || fail "a damaged download is deleted and never used"
DOWNLOAD=model calls anarchy-dictation-model high 2>/dev/null
[[ $(anarchy-dictation-model) == "high" ]] && grep -qx "systemctl --user try-restart voxtype.service" "$DICTATION_LOG" || fail "a finished download is put to use"
if VOXTYPE_VERSION=1.4.1 DOWNLOAD=model anarchy-dictation-model max 2>/dev/null; then fail "Max is refused on a Voxtype that can't run it"; fi
[[ $(anarchy-dictation-model) == "high" ]] || fail "a refused model leaves the choice alone"
pass "a model is used only once it arrived whole and Voxtype can run it"

personal="$XDG_CONFIG_HOME/voxtype/config.toml"
mkdir -p "${personal%/*}"
cp "$ROOT/default/voxtype/config.toml" "$personal"
printf '\n[parakeet]\nmodel = "mine"\n' >>"$personal"
config="$XDG_RUNTIME_DIR/voxtype/config.toml"
read_config() {
  python3 -c 'import sys, tomllib; c = tomllib.load(open(sys.argv[1], "rb")); e = c[c["engine"]]; print(c["engine"], e["model"].split("/")[-1], e.get("language", "-"), c["audio"]["max_duration_secs"])' "$config"
}
anarchy-dictation-daemon
[[ $(<"$DICTATION_LOG") == "-q -c $config daemon" ]] || fail "the daemon runs on the config made for it" "$(<"$DICTATION_LOG")"
[[ $(read_config) == "parakeet test-parakeet-ultra-Q4_K_M.gguf - 300" ]] || fail "the chosen model replaces the config's and the rest stays" "$(read_config)"
backend_used() {
  anarchy-dictation-daemon
  python3 -c 'import sys, tomllib; c = tomllib.load(open(sys.argv[1], "rb")); print(c[c["engine"]]["gguf_backend"])' "$config"
}
[[ $(backend_used) == "cpu" ]] || fail "dictation runs on the processor until told otherwise"
calls anarchy-dictation-device gpu
grep -qx "systemctl --user try-restart voxtype.service" "$DICTATION_LOG" && [[ $(backend_used) == "auto" ]] || fail "a chosen graphics card is used"
printf model >"$models/$(jq -r .light.file "$fixture/default/voxtype/tiers.json")"
anarchy-dictation-model light
[[ $(backend_used) == "cpu" ]] || fail "Light, which has no graphics card support, stays on the processor"
DOWNLOAD=model anarchy-dictation-model max 2>/dev/null
LC_ALL=de_DE.UTF-8 anarchy-dictation-daemon
[[ $(read_config) == "cohere test-cohere-transcribe-2.0-Q8_0.gguf de 300" ]] || fail "Max starts on the system's language" "$(read_config)"
LC_ALL=hi_IN.UTF-8 anarchy-dictation-daemon
[[ $(read_config) == *" en 300" ]] || fail "Max starts on English for a language it lacks" "$(read_config)"
rm "$models/test-cohere-transcribe-2.0-Q8_0.gguf"
anarchy-dictation-daemon
[[ $(read_config) == "gguf test-parakeet-tdt_ctc-110m-Q8_0.gguf en 300" ]] || fail "a model whose file is gone gives way to Light" "$(read_config)"
anarchy-dictation-model --remove high
anarchy-dictation-model --remove max
[[ $(anarchy-dictation-model) == "light" && -z $(find "$models" -name '*ultra*' -o -name '*cohere*') ]] || fail "removing the model in use goes back to Light"
export ANARCHY_PATH="$ROOT"
pass "the daemon runs the chosen model on top of the config that applies"

printf 'XKBLAYOUT=us\n' >"$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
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
[[ $(bound_keys) == $'ALT + SPACE\tanarchy-dictation toggle\nALT + Alt_R\tanarchy-dictation start\tanarchy-dictation stop' ]] ||
  fail "Alt + Space toggles dictation and Right Alt records while held" "$(bound_keys)"
[[ -z $(NO_VOXTYPE=1 bound_keys) ]] || fail "without Voxtype the keys stay the apps'"
anarchy-toggle dictation-off on
[[ -z $(bound_keys) ]] || fail "dictation that is off leaves the keys to the apps"
anarchy-toggle dictation-off off
pass "the dictation keys are bound only while dictation is on"

# Hyprland resolves binds against the first layout, so Right Alt is Alt_R when
# US leads and ISO_Level3_Shift when an AltGr layout does. Where any layout
# types with AltGr, Right Alt records only once held alone, so AltGr + 2 still
# types @. Prints each push-to-talk key, and "hold" when it waits like that.
push_to_talk() {
  printf 'XKBLAYOUT=%s\nXKBVARIANT=%s\n' "$1" "${2:-}" > "$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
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
rm -r "$XDG_CONFIG_HOME/fcitx5" "$XDG_CONFIG_HOME/anarchy/keyboard-layouts"
pass "Right Alt records at once on US and once held alone where it is AltGr"
