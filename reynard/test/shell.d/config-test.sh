#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

export PATH="$ROOT/bin:$PATH"
# Reload this session's Hyprland, as a desktop does, even when run over ssh.
export HYPRLAND_INSTANCE_SIGNATURE=test

require_command jq
require_command lua
require_command python3

jq empty "$ROOT/config/reynard/shell.json"
pass "default shell.json is valid JSON"

jq -e '.version == 1 and ([.bar.layout[("left", "centerBegin", "center", "centerEnd", "right")] | type == "array"] | all)' "$ROOT/config/reynard/shell.json" >/dev/null
pass "default shell.json has versioned bar layout"

# Every CLI write goes through the normalizer, which keeps every bar section a
# list, the ones beside the center box included.
normalized=$(REYNARD_PATH="$ROOT" bash -c 'source "$REYNARD_PATH/bin/reynard-shell-config" && jq -c "$NORMALIZE | .bar.layout" <<<"{\"bar\":{\"layout\":{\"centerBegin\":null}}}"')
[[ $normalized == '{"centerBegin":[],"left":[],"center":[],"centerEnd":[],"right":[]}' ]] ||
  fail "shell config normalizer keeps every bar section a list" "$normalized"
pass "shell config normalizer keeps every bar section a list"

ROOT="$ROOT" python3 <<'PY'
import json
import os
import sys
from pathlib import Path

root = Path(os.environ["ROOT"])
config = json.loads((root / "config/reynard/shell.json").read_text())
manifests = {}
for manifest_path in (root / "shell/plugins").glob("**/*.manifest.json"):
  data = json.loads(manifest_path.read_text())
  manifests[data.get("id", "")] = (manifest_path, data)
for manifest_path in (root / "shell/plugins").glob("**/manifest.json"):
  data = json.loads(manifest_path.read_text())
  manifests[data.get("id", "")] = (manifest_path, data)

entries = []
for section in ("left", "centerBegin", "center", "centerEnd", "right"):
  entries.extend(config["bar"]["layout"][section])

missing = []
bad = []
for entry in entries:
  widget_id = entry["id"] if isinstance(entry, dict) else str(entry)
  if not widget_id.startswith("reynard."):
    continue

  row = manifests.get(widget_id)
  if row is None:
    missing.append(widget_id)
    continue
  manifest_path, manifest = row

  if "bar-widget" not in manifest.get("kinds", []):
    bad.append(f"{widget_id}: missing bar-widget kind")
  entry_point = manifest.get("entryPoints", {}).get("barWidget")
  if not entry_point:
    bad.append(f"{widget_id}: missing barWidget entry point")
  elif not (manifest_path.parent / entry_point).exists():
    bad.append(f"{widget_id}: missing {entry_point}")

if missing or bad:
  for item in missing:
    print(f"missing manifest for {item}", file=sys.stderr)
  for item in bad:
    print(item, file=sys.stderr)
  sys.exit(1)
PY
pass "default bar widget ids resolve to manifests and entry points"

REYNARD_PATH="$ROOT" lua - <<'LUA' || fail "Hyprland bootstrap reloads cached Reynard config modules"
package.loaded["default.hypr.reynard"] = true
package.loaded["default.hypr.require_optional"] = true
package.loaded["hypr.looknfeel"] = true
package.loaded["reynard.current.theme.hyprland"] = true
package.loaded["unrelated.module"] = true

dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")

assert(package.loaded["default.hypr.reynard"] == nil)
assert(package.loaded["default.hypr.require_optional"] == nil)
assert(package.loaded["hypr.looknfeel"] == nil)
assert(package.loaded["reynard.current.theme.hyprland"] == nil)
assert(package.loaded["unrelated.module"] == true)
LUA
pass "Hyprland bootstrap reloads cached Reynard config modules"

TMPDIR=$(mktemp -d)
mkdir -p "$TMPDIR/home/.config/reynard"

config_home="$TMPDIR/xdg config"
effective_shell_config() {
  HOME="$TMPDIR/home" XDG_CONFIG_HOME="$config_home" REYNARD_PATH="$ROOT" bash -c '
    source "$REYNARD_PATH/bin/reynard-shell-config"
    source_file
  '
}
[[ $(effective_shell_config) == "$ROOT/config/reynard/shell.json" && ! -e $config_home ]] ||
  fail "the shell CLI reads the image defaults without creating a user file"
mkdir -p "$config_home/reynard"
printf '%s\n' '{ "version": 1 }' >"$config_home/reynard/shell.json"
[[ $(effective_shell_config) == "$config_home/reynard/shell.json" ]] ||
  fail "the shell CLI reads the override under XDG_CONFIG_HOME"
pass "the shell CLI reads the XDG override and falls back to the image config"

# The bar keeps its blur toggle where Hyprland reads it, under XDG_STATE_HOME,
# so that points into the test home too.
export XDG_STATE_HOME="$TMPDIR/home/.local/state"

ipc_mock_bin="$TMPDIR/ipc-mock"
mkdir -p "$ipc_mock_bin"
cat >"$ipc_mock_bin/reynard-shell" <<'SH'
#!/bin/bash
set -euo pipefail

mkdir -p "$HOME/.local/state/reynard"
printf '%s\n' "$*" >>"$HOME/.local/state/reynard/shell-ipc-calls"
printf 'ok\n'
SH
chmod +x "$ipc_mock_bin/reynard-shell"
export PATH="$ipc_mock_bin:$PATH"

cat >"$TMPDIR/home/.config/reynard/shell.json" <<'JSON'
{
  "version": 1,
  "bar": {
    "layout": {
      "left": [{ "id": "reynard.menu" }, { "id": "reynard.workspaces" }, { "id": "reynard.active-window" }],
      "center": [{ "id": "reynard.clock" }, { "id": "reynard.weather" }, { "id": "reynard.system-update" }, { "id": "reynard.tailscale" }],
      "right": [{ "id": "reynard.tray" }, { "id": "reynard.microphone" }, { "id": "reynard.bluetooth" }]
    }
  },
  "plugins": []
}
JSON

mkdir -p "$TMPDIR/home/.config/reynard/plugins/local.demo-bar"
cat >"$TMPDIR/home/.config/reynard/plugins/local.demo-bar/manifest.json" <<'JSON'
{
  "schemaVersion": 1,
  "id": "local.demo-bar",
  "name": "Demo bar",
  "version": "1.0.0",
  "author": "Test",
  "description": "Replacement bar for config tests",
  "kinds": ["bar"],
  "entryPoints": { "bar": "Bar.qml" }
}
JSON
touch "$TMPDIR/home/.config/reynard/plugins/local.demo-bar/Bar.qml"

if HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar use local.nonexistent-bar 2>/dev/null; then
  fail "bar use accepted an unknown bar option"
fi
pass "bar use rejects an unknown bar option"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar use local.demo-bar
jq -e '.bar.id == "local.demo-bar"' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell config selects a bar option"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar reset
jq -e '.bar.id == null' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell config resets to built-in bar option"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar move reynard.active-window right
grep -Fqx 'shell moveBarWidget reynard.active-window {"section":"right"}' \
  "$TMPDIR/home/.local/state/reynard/shell-ipc-calls"
pass "bar move accepts a positional target section"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar move reynard.active-window left
grep -Fqx 'shell moveBarWidget reynard.active-window {"section":"left"}' \
  "$TMPDIR/home/.local/state/reynard/shell-ipc-calls"
pass "bar move can restore a widget with positional syntax"

if HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar move reynard.active-window left --section right 2>/dev/null; then
  fail "bar move accepted positional and flagged target sections"
fi
pass "bar move rejects conflicting target section syntax"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar position bottom
jq -e '
  .bar.position == "bottom" and
  .plugins == []
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell config sets bar position"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar transparent true
jq -e '
  .bar.background == "none" and
  .bar.position == "bottom" and
  .plugins == []
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell config sets bar transparency"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar transparent toggle
jq -e '.bar.background == "opaque"' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell config toggles bar transparency"

# The bar background is opaque, glassy or none. A glassy bar needs Hyprland's
# blur, so the bar-glassy toggle follows it.
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"%s/hyprctl.log"\n' "$TMPDIR" >"$ipc_mock_bin/hyprctl"
chmod +x "$ipc_mock_bin/hyprctl"
glass_toggle="$TMPDIR/home/.local/state/reynard/toggles/hypr/bar-glassy.lua"
bar_background() { HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar background "$@"; }

bar_background opaque >/dev/null
[[ $(bar_background) == "opaque" ]] || fail "an opaque bar background is reported"
bar_background glassy >/dev/null
jq -e '.bar.background == "glassy"' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null ||
  fail "shell config sets a glassy bar"
[[ $(bar_background) == "glassy" ]] || fail "a glassy bar background is reported"
[[ -f $glass_toggle ]] || fail "a glassy bar turns on Hyprland's blur behind it"
grep -qx 'reload' "$TMPDIR/hyprctl.log" || fail "a glassy bar reloads Hyprland"
bar_background none >/dev/null
jq -e '.bar.background == "none"' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null ||
  fail "a bar without a background is stored as none"
[[ ! -f $glass_toggle ]] || fail "a bar without a background turns Hyprland's blur off again"
pass "shell config sets the bar background, and Hyprland's blur follows a glassy one"

seen=()
for _ in 1 2 3; do
  bar_background cycle >/dev/null
  seen+=("$(bar_background)")
done
[[ ${seen[*]} == "glassy opaque none" ]] || fail "the bar background cycles from clear to glassy to opaque and around" "${seen[*]}"
bar_background auto >/dev/null
[[ -f $glass_toggle ]] || fail "an auto bar has its blur ready"
bar_background cycle >/dev/null
[[ $(bar_background) == "opaque" ]] || fail "cycling an auto bar always changes how it looks"
if bar_background frosted 2>/dev/null; then
  fail "an unknown bar background is refused"
fi
: >"$TMPDIR/hyprctl.log"
bar_background opaque >/dev/null
[[ ! -s $TMPDIR/hyprctl.log ]] || fail "Hyprland reloads only when the bar's glass changes"
pass "the bar background cycles through its looks and refuses unknown ones"

# transparent stays for scripts written against it: true is none, false opaque.
bar_background glassy >/dev/null
HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar transparent true >/dev/null
[[ $(bar_background) == "none" ]] || fail "transparent true leaves the bar without a background"
HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar transparent toggle >/dev/null
[[ $(bar_background) == "opaque" ]] || fail "toggling transparency off makes the bar opaque"
# A shell.json from before background says transparent, which reads as none
# when true and opaque when false, and is dropped once a background is set.
# Omitting both falls back to none.
jq '.bar.transparent = true | del(.bar.background)' "$TMPDIR/home/.config/reynard/shell.json" >"$TMPDIR/legacy.json" &&
  mv "$TMPDIR/legacy.json" "$TMPDIR/home/.config/reynard/shell.json"
[[ $(bar_background) == "none" ]] || fail "an older transparent bar reads as no background"
jq '.bar.transparent = false | del(.bar.background)' "$TMPDIR/home/.config/reynard/shell.json" >"$TMPDIR/legacy.json" &&
  mv "$TMPDIR/legacy.json" "$TMPDIR/home/.config/reynard/shell.json"
[[ $(bar_background) == "opaque" ]] || fail "an older opaque bar reads as opaque"
jq 'del(.bar.background, .bar.transparent)' "$TMPDIR/home/.config/reynard/shell.json" >"$TMPDIR/legacy.json" &&
  mv "$TMPDIR/legacy.json" "$TMPDIR/home/.config/reynard/shell.json"
[[ $(bar_background) == "none" ]] || fail "a bar without a background key defaults to none"
bar_background glassy >/dev/null
jq -e '.bar.background == "glassy" and (.bar | has("transparent") | not)' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null ||
  fail "setting a background drops the older transparent flag"
pass "the older transparent form still sets and reads as the bar background"

# Restoring the default bar also restores its clear background, and the blur
# behind a glassy one goes with it.
bar_background glassy >/dev/null
[[ -f $glass_toggle ]] || fail "a glassy bar has its blur on before defaults"
HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar defaults >/dev/null
[[ $(bar_background) == "none" && ! -f $glass_toggle ]] || fail "reynard bar defaults restores the clear background and turns a glassy bar's blur off"
pass "restoring the default bar restores the clear background and turns a glassy bar's blur off"

# A background set by editing shell.json gets its blur when the shell syncs it.
jq '.bar.background = "glassy"' "$TMPDIR/home/.config/reynard/shell.json" >"$TMPDIR/edited.json" &&
  mv "$TMPDIR/edited.json" "$TMPDIR/home/.config/reynard/shell.json"
HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar sync-glass
[[ -f $glass_toggle ]] || fail "syncing a hand-edited glassy bar turns its blur on"
jq '.bar.background = "opaque"' "$TMPDIR/home/.config/reynard/shell.json" >"$TMPDIR/edited.json" &&
  mv "$TMPDIR/edited.json" "$TMPDIR/home/.config/reynard/shell.json"
HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar sync-glass
[[ ! -f $glass_toggle ]] || fail "syncing a hand-edited opaque bar turns its blur off"
pass "a bar background edited into shell.json gets its blur synced"

# A glassy bar whose blur can't be turned on keeps the background it had.
toggles_dir="${glass_toggle%/*}"
chmod a-w "$toggles_dir"
if bar_background glassy >/dev/null 2>&1; then
  chmod u+w "$toggles_dir"
  fail "a bar whose blur can't be turned on reports failure"
fi
chmod u+w "$toggles_dir"
[[ $(bar_background) == "opaque" && ! -f $glass_toggle ]] || fail "a bar whose blur can't be turned on keeps its old background" "$(bar_background)"
pass "a bar whose blur can't change keeps its old background"

# A clear bar picks whichever theme color reads over the wallpaper, and asks
# for a soft mist when neither holds legible contrast.
if command -v magick >/dev/null; then
  bar_text_over() {
    magick -size 64x64 "xc:$1" "$TMPDIR/wallpaper.png"
    reynard-bar-text-color top 26 "#a9b1d6" "#1a1b26" --background "$TMPDIR/wallpaper.png" --screen 1920x1080
  }

  [[ $(bar_text_over "#1a1b26") == "#a9b1d6" ]] || fail "legible theme text stays as it is on a clear bar" "$(bar_text_over "#1a1b26")"
  [[ $(bar_text_over "#e8e8f0") == "#1a1b26" ]] || fail "light wallpaper switches a clear bar to the dark theme color" "$(bar_text_over "#e8e8f0")"
  [[ $(bar_text_over "#595c6e") == "mist" ]] || fail "low-contrast mid-tone wallpaper requests a soft mist" "$(bar_text_over "#595c6e")"
  pass "a clear bar picks a legible theme color or requests a soft mist over the wallpaper"
fi

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar set reynard.bluetooth enabled false --json
grep -Fqx 'shell setBarWidget reynard.bluetooth enabled false {}' \
  "$TMPDIR/home/.local/state/reynard/shell-ipc-calls"
pass "bar set accepts false JSON values"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar set reynard.bluetooth optional null --json
grep -Fqx 'shell setBarWidget reynard.bluetooth optional null {}' \
  "$TMPDIR/home/.local/state/reynard/shell-ipc-calls"
pass "bar set accepts null JSON values"

if HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar set reynard.bluetooth broken '{' --json 2>/dev/null; then
  fail "bar set accepted malformed JSON"
fi
pass "bar set rejects malformed JSON"

if HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" reynard-bar set reynard.bluetooth broken 'false null' --json 2>/dev/null; then
  fail "bar set accepted multiple JSON values"
fi
pass "bar set rejects multiple JSON values"

mock_bin="$TMPDIR/mock-bin"
mkdir -p "$mock_bin"

cat >"$mock_bin/reynard-refresh-config" <<'SH'
#!/bin/bash
set -euo pipefail

relative_path="${1:-}"
[[ -n $relative_path ]] || exit 1
mkdir -p "$HOME/.config/$(dirname "$relative_path")"
cp "$REYNARD_PATH/config/$relative_path" "$HOME/.config/$relative_path"
SH

cat >"$mock_bin/reynard-restart-shell" <<'SH'
#!/bin/bash
set -euo pipefail

mkdir -p "$HOME/.local/state/reynard"
touch "$HOME/.local/state/reynard/restart-shell-called"
SH

cat >"$mock_bin/reynard-shell" <<'SH'
#!/bin/bash
[[ ${REYNARD_TEST_SHELL_DOWN:-0} == "1" ]] && exit 1
printf 'ok\n'
SH

cat >"$mock_bin/reynard-runs-dropbox" <<'SH'
#!/bin/bash
set -euo pipefail

[[ ${REYNARD_TEST_DROPBOX:-0} == "1" ]]
SH

cat >"$mock_bin/reynard-runs-tailscale" <<'SH'
#!/bin/bash
set -euo pipefail

[[ ${REYNARD_TEST_TAILSCALE:-0} == "1" ]]
SH

chmod +x "$mock_bin"/*
mock_path="$mock_bin:$ROOT/bin:$PATH"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" PATH="$mock_path" REYNARD_TEST_DROPBOX=0 REYNARD_TEST_TAILSCALE=0 reynard-bar defaults
jq -e --slurpfile defaults "$ROOT/config/reynard/shell.json" '
  .bar == $defaults[0].bar and
  .plugins == []
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "bar defaults restores the stock bar"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" PATH="$mock_path" REYNARD_TEST_DROPBOX=1 REYNARD_TEST_TAILSCALE=1 reynard-bar defaults
jq -e '
  def ids: map(.id // .);
  (.bar.layout.right | ids) as $right |
  ($right | index("reynard.tray")) as $tray |
  ($right | index("reynard.tailscale") == $tray + 1) and
  ($right | index("reynard.dropbox") == $tray + 2) and
  ([.bar.layout[]] | map(ids) | add | map(select(. == "reynard.tailscale")) | length == 1)
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "bar defaults places plugins for running optional services"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" PATH="$mock_path" \
  REYNARD_TEST_SHELL_DOWN=1 REYNARD_TEST_DROPBOX=1 REYNARD_TEST_TAILSCALE=1 \
  reynard-bar defaults
jq -e '
  def ids: map(.id // .);
  (.bar.layout.right | ids) as $right |
  ($right | index("reynard.tray")) as $tray |
  ($right | index("reynard.tailscale") == $tray + 1) and
  ($right | index("reynard.dropbox") == $tray + 2) and
  ([.bar.layout[]] | map(ids) | add | map(select(. == "reynard.tailscale")) | length == 1)
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "bar defaults places service widgets without a running shell"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" PATH="$mock_path" REYNARD_TEST_DROPBOX=0 REYNARD_TEST_TAILSCALE=0 reynard-refresh-shell
jq -e '
  def ids: map(.id // .);
  ([.bar.layout[]] | map(ids) | add) as $all |
  ($all | index("reynard.dropbox") == null) and
  ($all | index("reynard.tailscale") == null)
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
pass "shell refresh keeps optional service widgets absent when services are unavailable"

HOME="$TMPDIR/home" REYNARD_PATH="$ROOT" PATH="$mock_path" REYNARD_TEST_DROPBOX=1 REYNARD_TEST_TAILSCALE=1 reynard-refresh-shell
jq -e '
  def ids: map(.id // .);
  (.bar.layout.right | ids) as $right |
  ($right | index("reynard.tray")) as $tray |
  ($right | index("reynard.tailscale") == $tray + 1) and
  ($right | index("reynard.dropbox") == $tray + 2) and
  ([.bar.layout[]] | map(ids) | add | map(select(. == "reynard.tailscale")) | length == 1)
' "$TMPDIR/home/.config/reynard/shell.json" >/dev/null
[[ -f $TMPDIR/home/.local/state/reynard/restart-shell-called ]] || fail "shell refresh restarts shell"
pass "shell refresh places optional service widgets when services are available"
