#!/bin/bash

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

require_command lua

for newer_options in false true; do
  REYNARD_NEWER_OPTIONS="$newer_options" lua - <<'LUA' || fail "look and feel loads before and after a Hyprland upgrade"
local supported = os.getenv("REYNARD_NEWER_OPTIONS") == "true"
local newer = {
  ["misc.bell_sound"] = "default",
  ["misc.startup_hold_layer"] = "",
  ["misc.disable_watchdog_warning"] = false,
  ["cursor.hide_at_startup"] = false,
}
local set = {}
hl = {
  plugin = { load = function() end },
  get_config = function(key)
    assert(newer[key] ~= nil, key)
    if supported then return newer[key] end
    return nil, "unknown config key '" .. key .. "'"
  end,
  config = function(config)
    for section, options in pairs(config) do
      for option, value in pairs(options) do
        local key = section .. "." .. option
        assert(supported or newer[key] == nil, "unknown config key '" .. key .. "'")
        set[key] = value
      end
    end
  end,
  curve = function() end,
  animation = function() end,
}
dofile(os.getenv("ROOT") .. "/default/hypr/looknfeel.lua")
assert(set["misc.bell_sound"] == (supported and "none" or nil))
assert(set["misc.startup_hold_layer"] == (supported and "overlay:reynard-background" or nil))
assert(set["misc.disable_watchdog_warning"] == (supported or nil))
assert(set["cursor.hide_at_startup"] == (supported or nil))
LUA
done
pass "look and feel applies optional startup settings only when the running compositor supports them"

run_application_bindings() {
  local home="$1"
  local prelude="${2:-}"

  REYNARD_REGION_FILE="${REYNARD_REGION_FILE:-$tmpdir/no-region}" HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_STATE_HOME="$home/.local/state" REYNARD_PATH="$ROOT" REYNARD_BINDING_PRELUDE="$prelude" lua - <<'LUA'
package.path = os.getenv("HOME") .. "/.config/?.lua;" .. os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path

local prelude = os.getenv("REYNARD_BINDING_PRELUDE") or ""
if prelude ~= "" then
  assert(load(prelude))()
end

hl = {
  plugin = { load = function() end },
  dsp = {
    exec_cmd = function(command)
      return { kind = "exec", arg = command }
    end,
  },
  bind = function(keys, dispatcher, opts)
    opts = opts or {}
    if opts.description then
      print(keys .. "\t" .. opts.description)
    end
  end,
}

require("default.hypr.helpers")
require("default.hypr.bindings.applications")
LUA
}

run_reynard_bindings() {
  local home="$1"
  local prelude="${2:-}"
  local entry="${3:-}"
  local config_home="${4:-$home/.config}"

  REYNARD_REGION_FILE="${REYNARD_REGION_FILE:-$tmpdir/no-region}" HOME="$home" XDG_CONFIG_HOME="$config_home" XDG_STATE_HOME="$home/.local/state" REYNARD_PATH="$ROOT" REYNARD_BINDING_PRELUDE="$prelude" REYNARD_TEST_ENTRY="$entry" lua - <<'LUA'
package.path = os.getenv("HOME") .. "/.config/?.lua;" .. os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path

local function proxy()
  return setmetatable({}, {
    __index = function(self, key)
      local value = proxy()
      rawset(self, key, value)
      return value
    end,
    __call = function()
      return {}
    end,
  })
end

local prelude = os.getenv("REYNARD_BINDING_PRELUDE") or ""
if prelude ~= "" then
  assert(load(prelude))()
end

local gap
hl = setmetatable({
  dsp = proxy(),
  bind = function(keys, dispatcher, opts)
    opts = opts or {}
    if opts.description then
      print(keys .. "\t" .. opts.description)
    end
  end,
  config = function(config)
    if config.general and config.general.gaps_in ~= nil then gap = config.general.gaps_in end
  end,
  env = function() end,
  monitor = function() end,
  window_rule = function() end,
  workspace_rule = function() end,
  layer_rule = function() end,
  gesture = function() end,
  animation = function() end,
  curve = function() end,
  exec_cmd = function() end,
  dispatch = function() end,
  on = function() end,
  timer = function() end,
  get_config = function() return nil end,
  get_active_window = function() return nil end,
  -- The image installs collar, so the titlebars load its plugin.
  plugin = { load = function() end },
}, {
  __index = function()
    return function()
      return {}
    end
  end,
})

local entry = os.getenv("REYNARD_TEST_ENTRY")
if entry ~= "" then
  dofile(os.getenv("REYNARD_PATH") .. "/" .. entry)
  print("gaps_in=" .. tostring(gap))
else
  require("default.hypr.reynard")
end
LUA
}

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

fresh_home="$tmpdir/fresh-home"
mkdir -p "$fresh_home"
fresh_output=$(run_application_bindings "$fresh_home")
grep -Fq $'SUPER + RETURN	Terminal' <<<"$fresh_output" || fail "default application bindings include essentials"
grep -Fq $'SUPER + ALT + RETURN	Tmux' <<<"$fresh_output" || fail "default application bindings include Tmux"
pass "default application bindings load from package defaults"

image_entry=default/hypr/hyprland.lua
output=$(run_reynard_bindings "$fresh_home" "" "$image_entry") || fail "image entry works with an empty home"
grep -Fxq 'gaps_in=5' <<<"$output" || fail "image entry applies the built-in gaps"
[[ ! -e $fresh_home/.config ]] || fail "image entry does not seed user config"
pass "image entry works with an empty home"

user_config="$tmpdir/override configs"
mkdir -p "$user_config/hypr"
printf '%s\n' 'hl.config({ general = { gaps_in = 0 } })' >"$user_config/hypr/looknfeel.lua"
printf '%s\n' 'reynard_default_bindings = false' >"$user_config/hypr/early.lua"
for entry in "$image_entry" config/hypr/hyprland.lua; do
  output=$(run_reynard_bindings "$fresh_home" "" "$entry" "$user_config") || fail "entry loads optional user modules"
  [[ $output == "gaps_in=0" ]] || fail "XDG user config sets gaps and disables default bindings" "$output"
done
pass "image and example entries respect the early switch and XDG user overrides"

# What Settings writes counts for everyone: the image entry loads it itself, and
# leaves it to a hyprland.lua of the user's own, which the app adds it to.
echo 'den_loaded = (den_loaded or 0) + 1; io.stdout:write("settings loaded\n")' >"$user_config/hypr/den.lua"
[[ $(run_reynard_bindings "$fresh_home" "" "$image_entry" "$user_config" | grep -c "settings loaded") == 1 ]] ||
  fail "image entry loads what Settings saved"
touch "$user_config/hypr/hyprland.lua"
[[ $(run_reynard_bindings "$fresh_home" "" "$image_entry" "$user_config" | grep -c "settings loaded") == 0 ]] ||
  fail "image entry leaves Settings' file to the user's own entry"
rm "$user_config/hypr/hyprland.lua" "$user_config/hypr/den.lua"
pass "what Settings saved is loaded without a hyprland.lua of one's own"

printf '%s\n' 'this file has a Lua syntax error' >"$user_config/hypr/input.lua"
if output=$(run_reynard_bindings "$fresh_home" "" "$image_entry" "$user_config" 2>&1); then
  fail "image entry reports a broken optional module"
fi
[[ $output == *"$user_config/hypr/input.lua"* ]] || fail "the error identifies the user's input module" "$output"
pass "image entry reports a broken optional module"

session_entry="$ROOT/../images/system_files/shared/usr/libexec/reynard/start-hyprland"
launch_config() {
  HOME="$fresh_home" XDG_CONFIG_HOME="$user_config" REYNARD_PATH="$ROOT" bash -c '
    exec() { printf "%s\n" "$@"; }
    source "$1"
  ' bash "$session_entry" | tail -1
}
[[ $(launch_config) == "$ROOT/$image_entry" ]] || fail "launcher selects the image entry when the user entry is absent"
user_entry="$user_config/hypr/hyprland.lua"
ln -s "$tmpdir/dotfiles/hyprland.lua" "$user_entry"
[[ $(launch_config) == "$user_entry" ]] || fail "the launcher keeps a dangling user entry visible to Hyprland"
[[ -L $user_entry && ! -e $user_entry ]] || fail "the launcher leaves the dangling link alone"
mkdir -p "$tmpdir/dotfiles"
touch "$tmpdir/dotfiles/hyprland.lua"
[[ $(launch_config) == "$user_entry" ]] || fail "the launcher prefers the user's custom entry"
pass "launcher uses the image entry only when the user entry is absent"

no_bindings_home="$tmpdir/no-bindings-home"
mkdir -p "$no_bindings_home"
no_bindings_output=$(run_reynard_bindings "$no_bindings_home" 'reynard_default_bindings = false') ||
  fail "default binding variable disables all Reynard bindings"
[[ -z $no_bindings_output ]] || fail "default binding variable disables all Reynard bindings" "$no_bindings_output"
pass "default binding variable disables all Reynard bindings"

dictation_home="$tmpdir/dictation-home"
missing_bin="$tmpdir/missing-bin"
mkdir -p "$dictation_home/.config" "$missing_bin"
ln -s "$(command -v lua)" "$missing_bin/lua"
ln -s "$(command -v lspci)" "$missing_bin/lspci"
ln -s "$(command -v sort)" "$missing_bin/sort"
dictation_output=$(PATH="$missing_bin" run_reynard_bindings "$dictation_home") ||
  fail "dictation without Voxtype leaves application shortcuts available"
if grep -Fq 'dictation' <<<"$dictation_output"; then fail "dictation without Voxtype leaves application shortcuts available"; fi
printf '#!/bin/bash\nexit 0\n' > "$missing_bin/voxtype"
chmod +x "$missing_bin/voxtype"
dictation_output=$(PATH="$missing_bin" run_reynard_bindings "$dictation_home")
for binding in \
  $'ALT + SPACE\tToggle dictation' \
  $'ALT + Alt_R\tStart dictation (push-to-talk)' \
  $'ALT + Alt_R\tStop dictation (push-to-talk)'; do
  grep -Fq "$binding" <<<"$dictation_output" || fail "dictation bindings load once Voxtype is installed" "$binding"
done
pass "dictation bindings require Voxtype"

# Lazydocker is optional on new installs, while existing installs keep the hotkey.
lazydocker_bin="$tmpdir/lazydocker-bin"
mkdir -p "$lazydocker_bin"
touch "$lazydocker_bin/lazydocker"
chmod +x "$lazydocker_bin/lazydocker"
lazydocker_output=$(PATH="$lazydocker_bin:$PATH" run_application_bindings "$fresh_home")
grep -Fqx $'SUPER + SHIFT + D\tDocker' <<<"$lazydocker_output" ||
  fail "installed Lazydocker keeps its Docker shortcut"
pass "installed Lazydocker keeps its Docker shortcut"

missing_lazydocker_output=$(PATH="$missing_bin" run_application_bindings "$fresh_home") ||
  fail "missing Lazydocker skips its Docker shortcut"
if grep -Fq $'SUPER + SHIFT + D\tDocker' <<<"$missing_lazydocker_output"; then
  fail "missing Lazydocker skips its Docker shortcut"
fi
pass "missing Lazydocker skips its Docker shortcut"

# The original scratchpad stays separate from the Quake console.
scratchpad_home="$tmpdir/scratchpad-home"
mkdir -p "$scratchpad_home"
scratchpad_output=$(run_reynard_bindings "$scratchpad_home")
grep -Fqx $'SUPER + S	Toggle scratchpad' <<<"$scratchpad_output" ||
  fail "scratchpad keeps its existing toggle binding"
grep -Fqx $'SUPER + code:49	Toggle Quake console' <<<"$scratchpad_output" ||
  fail "Quake console has its own toggle binding"
grep -Fqx $'SUPER + ALT + S	Move window to scratchpad' <<<"$scratchpad_output" ||
  fail "scratchpad keeps its existing move binding"
grep -Fqx $'SUPER + SHIFT + code:49	Move window to Quake console' <<<"$scratchpad_output" ||
  fail "Quake console has its own move binding"
pass "scratchpad and Quake console have separate bindings"

# Hyprland matches a keysym bind against what a key types without Shift, so a
# bind on / moves to the key US types / on where / needs Shift, unless that key
# types a letter there instead: F on bépo, where it would take Super + F.
slash_key() {
  local home="$tmpdir/layout-$1-$2"
  mkdir -p "$home/.config/reynard"
  printf 'XKBLAYOUT=%s\nXKBVARIANT=%s\n' "$1" "$2" >"$home/.config/reynard/keyboard-layouts"
  run_reynard_bindings "$home" | awk -F '\t' '$2 == "Monitor scaling up" { print $1 }'
}
[[ $(slash_key us "") == "SUPER + SLASH" ]] || fail "/ binds stay on / where it types without Shift" "$(slash_key us "")"
[[ $(slash_key dk "") == "SUPER + code:61" ]] || fail "/ binds move to the key left of right Shift where / needs Shift" "$(slash_key dk "")"
[[ $(slash_key fr bepo) == "SUPER + SLASH" ]] || fail "/ binds never move onto a letter" "$(slash_key fr bepo)"
[[ $(slash_key rs latin) == "SUPER + code:61" ]] || fail "/ binds move to the key left of right Shift on Serbian Latin" "$(slash_key rs latin)"
[[ $(slash_key "rs,us" ",dvorak") == "SUPER + SLASH" ]] || fail "/ binds stay on / when Serbian Cyrillic promotes US Dvorak" "$(slash_key "rs,us" ",dvorak")"
pass "/ binds follow the leading keyboard layout"

# The panel hotkeys claim a row of keys that workspace switching already uses
# under other modifiers, so the count matters as much as the bindings: a tenth
# claim on SUPER + CTRL + a number is a collision with one of these.
panels_home="$tmpdir/panels-home"
mkdir -p "$panels_home"
panels_output=$(run_reynard_bindings "$panels_home")
for panel in 1 2 3 4 5 6 7 8 9; do
  grep -Fqx "SUPER + CTRL + code:$((panel + 9))"$'\t'"Bar panel $panel" <<<"$panels_output" ||
    fail "bar panel hotkeys count the right section" "$panel"
done
number_claims=$(cut -f1 <<<"$panels_output" | grep -cE '^SUPER \+ CTRL \+ code:1[0-9]$' || true)
(( number_claims == 9 )) ||
  fail "only the bar panel hotkeys bind SUPER + CTRL + a number" "$number_claims"
pass "bar panel hotkeys bind SUPER + CTRL + a number without a collision"

# Native Linux Steam games keep their own window class instead of
# steam_app_<appid>, so steam.lua detects them from SteamGameId in
# /proc/<pid>/environ on window.open and starts them fullscreen.
# Use Lua's own PID (with SteamGameId set) and this shell's PID (without it)
# so we read real /proc/<pid>/environ files with no background processes.
unset SteamGameId SteamAppId
HOME="$fresh_home" REYNARD_PATH="$ROOT" SteamGameId=239820 PLAIN_APP_PID="$$" lua - <<'LUA' || fail "native Steam games fullscreen on open while dialogs and non-Steam apps do not"
package.path = os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path
local handlers, dispatches = {}, {}
hl = {
  window_rule = function() end,
  on = function(event, fn) handlers[event] = fn end,
  dispatch = function(cmd) table.insert(dispatches, cmd) end,
  dsp = {
    window = {
      tag = function(spec) return { kind = "tag", tag = spec.tag, window = spec.window } end,
      fullscreen = function(spec) return { kind = "fullscreen", mode = spec.mode, action = spec.action, window = spec.window } end,
    },
  },
}
require("default.hypr.helpers")
require("default.hypr.apps.steam")
local on_open = assert(handlers["window.open"], "steam.lua did not subscribe to window.open")
local stat = assert(io.open("/proc/self/stat", "r"))
local game_pid = tonumber(stat:read("*a"):match("^(%d+)"))
stat:close()
local plain_pid = tonumber(os.getenv("PLAIN_APP_PID"))

local function check(win)
  dispatches = {}
  on_open(win)
  return dispatches
end

local native = check({ class = "Gamedevtycoon64-bin", pid = game_pid, floating = false, fullscreen = 0, tags = {} })
assert(#native == 3 and native[1].kind == "tag" and native[1].tag == "+steam-game", "native game not tagged")
assert(native[2].kind == "tag" and native[2].tag == "+game", "native game not tagged as a game")
assert(native[3].kind == "fullscreen" and native[3].mode == "fullscreen" and native[3].action == "set", "native game not fullscreened")

local on_float_ws = check({ class = "Gamedevtycoon64-bin", pid = game_pid, floating = true, fullscreen = 0, tags = { "reynard-mode-opened*" } })
assert(#on_float_ws == 3 and on_float_ws[3].kind == "fullscreen", "native game on floating workspace not fullscreened")

assert(#check({ class = "Gamedevtycoon64-bin", pid = game_pid, floating = true, fullscreen = 0, tags = {} }) == 0, "floating game dialog should stay floating")
assert(#check({ class = "google-chrome", pid = game_pid, floating = false, fullscreen = 0, tags = { "chromium-based-browser*" } }) == 0, "browser launched from a game should be ignored")
assert(#check({ class = "foot", pid = game_pid, floating = false, fullscreen = 0, tags = { "terminal*" } }) == 0, "terminal launched from a game should be ignored")
assert(#check({ class = "steam", pid = game_pid, floating = false, fullscreen = 0, tags = {} }) == 0, "steam client should be ignored")
assert(#check({ class = "steam_app_battlenet", pid = game_pid, floating = false, fullscreen = 0, tags = {} }) == 0, "battle.net should be ignored")
assert(#check({ class = "foot", pid = plain_pid, floating = false, fullscreen = 0, tags = {} }) == 0, "non-Steam window should be ignored")
LUA
pass "native Linux Steam games fullscreen on open without affecting dialogs or other apps"

# games.lua keeps the touchpad live while typing and hides an idle cursor only
# while a game window has focus, and puts back the configured values, including
# a user's own disable_while_typing = false and their own cursor timeout.
REYNARD_PATH="$ROOT" lua - <<'LUA' || fail "touchpad and cursor settings follow game focus"
package.path = os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path
local handlers, typing, cursor_timeout = {}, true, 0
hl = {
  window_rule = function() end,
  on = function(event, fn) handlers[event] = fn end,
  get_config = function(name)
    if name == "cursor.inactive_timeout" then return cursor_timeout end
    return typing
  end,
  config = function(c)
    if c.input then typing = c.input.touchpad.disable_while_typing end
    if c.cursor then cursor_timeout = c.cursor.inactive_timeout end
  end,
}
require("default.hypr.helpers")
require("default.hypr.apps.games")
local focus = assert(handlers["window.active"], "games.lua did not subscribe to window.active")
local game, other = { tags = { "game*" } }, { tags = {} }

focus(game)
assert(typing == false, "touchpad should stay live while typing in a game")
assert(cursor_timeout > 0, "an idle cursor should hide in a game")
focus(game)
focus(other)
assert(typing == true, "leaving a game should restore the configured value")
assert(cursor_timeout == 0, "leaving a game should stop hiding the idle cursor")
focus(nil)
assert(typing == true, "an empty workspace is not a game")

typing = false
focus(game)
focus(other)
assert(typing == false, "a user's own disable_while_typing = false should survive leaving a game")

cursor_timeout = 5
focus(game)
assert(cursor_timeout == 5, "a user's own cursor timeout should be kept in a game")
focus(other)
assert(cursor_timeout == 5, "a user's own cursor timeout should survive leaving a game")
LUA
pass "touchpad stays live while typing and an idle cursor hides only while a game has focus"

# ── NVIDIA overlay configuration ─────────────────────────────────────────────

nvidia_root="$tmpdir/nvidia-reynard"
plain_root="$tmpdir/plain-reynard"
mkdir -p "$nvidia_root/default/hypr" "$plain_root/default/hypr"
ln -s "$ROOT/default/hypr"/*.lua "$plain_root/default/hypr/"
rm -f "$plain_root/default/hypr/nvidia.lua"
ln -s "$ROOT/default/hypr"/*.lua "$nvidia_root/default/hypr/"
rm -f "$nvidia_root/default/hypr/nvidia.lua"
nvidia_overlay="$ROOT/../images/system_files/nvidia"
[[ -f $nvidia_overlay/usr/share/reynard/default/hypr/nvidia.lua ]] ||
  fail "NVIDIA overlay ships default/hypr/nvidia.lua"
[[ -x $nvidia_overlay/usr/libexec/reynard/hw-nvidia-display ]] ||
  fail "NVIDIA overlay ships executable hw-nvidia-display"
cp "$nvidia_overlay/usr/share/reynard/default/hypr/nvidia.lua" "$nvidia_root/default/hypr/nvidia.lua"
for sub in bin; do
  ln -s "$ROOT/$sub" "$nvidia_root/$sub"
  ln -s "$ROOT/$sub" "$plain_root/$sub"
done

make_pci_fixture() {
  local dir="$1" igpu_boot="$2" dgpu_boot="$3"
  mkdir -p "$dir/0000:00:02.0" "$dir/0000:01:00.0"
  printf '0x030000\n' >"$dir/0000:00:02.0/class"
  printf '0x8086\n' >"$dir/0000:00:02.0/vendor"
  printf '%s\n' "$igpu_boot" >"$dir/0000:00:02.0/boot_vga"
  printf '0x030200\n' >"$dir/0000:01:00.0/class"
  printf '0x10de\n' >"$dir/0000:01:00.0/vendor"
  printf '%s\n' "$dgpu_boot" >"$dir/0000:01:00.0/boot_vga"
}

run_envs_lua() {
  local tree="$1" pci="$2" user_override="${3:-}"
  HOME="$fresh_home" XDG_CONFIG_HOME="$fresh_home/.config" XDG_STATE_HOME="$fresh_home/.local/state" \
    REYNARD_PATH="$tree" REYNARD_PCI_DEVICES_PATH="$pci" \
    REYNARD_HW_NVIDIA_DISPLAY="$nvidia_overlay/usr/libexec/reynard/hw-nvidia-display" \
    USER_ENV_OVERRIDE="$user_override" lua - <<'LUA'
package.path = os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path
local env_vars = {}
hl = setmetatable({
  plugin = { load = function() end },
  env = function(k, v) env_vars[k] = v end,
  config = function() end,
  exec_cmd = function() end,
  on = function() end,
}, {
  __index = function() return function() return {} end end,
})
require("default.hypr.helpers")
require("default.hypr.envs")
local extra = os.getenv("USER_ENV_OVERRIDE") or ""
if extra ~= "" then
  assert(load(extra))()
end
for _, key in ipairs({ "GSK_RENDERER", "NVD_BACKEND", "LIBVA_DRIVER_NAME", "__GLX_VENDOR_LIBRARY_NAME" }) do
  if env_vars[key] ~= nil then
    print(key .. "=" .. env_vars[key])
  end
end
LUA
}

pci_dgpu="$tmpdir/pci-dgpu"
pci_hybrid="$tmpdir/pci-hybrid"
make_pci_fixture "$pci_dgpu" 0 1
make_pci_fixture "$pci_hybrid" 1 0

dgpu_out=$(run_envs_lua "$nvidia_root" "$pci_dgpu")
[[ $dgpu_out == $'GSK_RENDERER=gl\nNVD_BACKEND=direct\nLIBVA_DRIVER_NAME=nvidia\n__GLX_VENDOR_LIBRARY_NAME=nvidia' ]] ||
  fail "NVIDIA display sets all four environment variables" "$dgpu_out"
pass "NVIDIA display sets all four environment variables"

hybrid_out=$(run_envs_lua "$nvidia_root" "$pci_hybrid")
[[ $hybrid_out == $'GSK_RENDERER=gl\nNVD_BACKEND=direct' ]] ||
  fail "hybrid laptop leaves LIBVA_DRIVER_NAME and __GLX_VENDOR_LIBRARY_NAME unset" "$hybrid_out"
pass "hybrid laptop leaves LIBVA_DRIVER_NAME and __GLX_VENDOR_LIBRARY_NAME unset"

plain_out=$(run_envs_lua "$plain_root" "$pci_dgpu")
[[ -z $plain_out ]] || fail "standard image without nvidia.lua sets no NVIDIA variables" "$plain_out"
pass "standard image without nvidia.lua sets no NVIDIA variables"

override_out=$(run_envs_lua "$nvidia_root" "$pci_dgpu" 'hl.env("GSK_RENDERER", "vulkan")')
grep -Fxq 'GSK_RENDERER=vulkan' <<<"$override_out" ||
  fail "user hl.env overrides NVIDIA defaults" "$override_out"
pass "user hl.env overrides NVIDIA defaults"
