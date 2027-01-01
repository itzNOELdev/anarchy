#!/bin/bash

# Each monitor's mode, position and scale, saved by the physical monitor, are
# applied whatever connector it turns up on. Runs default/hypr/monitor-settings.lua
# against a fake hl that records what the module asks of it.

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

require_command lua

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

mkdir -p "$tmpdir/state/reynard/monitors"
settings="$tmpdir/state/reynard/monitors/settings"

cat >"$tmpdir/fake.lua" <<'LUA'
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path

applied, env, handlers, monitors, identities = {}, {}, {}, {}, {}

hl = {
  get_monitors = function() return monitors end,
  env = function(name, value) env[name] = value end,
  on = function(name, handler) handlers[name] = handler end,
}

function record(spec) applied[#applied + 1] = spec end

o = { workspaces = { identities = function() return identities end } }

function plug(name, identity, fields)
  fields.name = name
  monitors[#monitors + 1] = fields
  identities[name] = identity
end

function load_module()
  applied, env = {}, {}
  package.loaded["default.hypr.monitor-settings"] = nil
  package.loaded["default.hypr.monitor-start"] = nil
  hl.monitor = record
  require("default.hypr.monitor-start").watch()
  for _, spec in ipairs(rules or {}) do hl.monitor(spec) end
  applied = {}
  return require("default.hypr.monitor-settings")
end

function check(condition, message)
  if not condition then error(message, 2) end
end
LUA

run_lua() {
  ROOT="$ROOT" XDG_STATE_HOME="$tmpdir/state" lua -e "dofile('$tmpdir/fake.lua')" - <<<"$1"
}

# The Pro Display was set on DP-1 and comes back on DP-2 through a dock. It
# gets its settings there, and only the ones chosen: the laptop, with only a
# scale saved, keeps whatever mode and position monitors.lua gives it.
printf '%s\t%s\t%s\t%s\n' \
  "5120x2880@60" "0x0" "2" "Apple Computer Inc ProDisplayXDR 0x0A110A08" \
  "" "" "1.6" "LG Display 0x0804" >"$settings"
run_lua '
plug("DP-2", "Apple Computer Inc ProDisplayXDR 0x0A110A08", { width = 5120, height = 2880, refresh_rate = 60, scale = 2, x = 0, y = 0 })
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 1.6, x = 2560, y = 0 })
load_module()
check(#applied == 2, "applies every saved monitor while the config loads, got " .. #applied)
check(applied[1].output == "DP-2" and applied[1].mode == "5120x2880@60" and applied[1].position == "0x0" and applied[1].scale == 2,
  "applies the monitor'"'"'s settings on its new connector")
check(applied[2].output == "eDP-1" and applied[2].scale == 1.6 and applied[2].mode == nil and applied[2].position == nil,
  "applies only the settings chosen")
' || fail "monitor settings follow the monitor and set only what was chosen"
pass "monitor settings follow the monitor and set only what was chosen"

# Plugged in again, a monitor already running as saved is left alone; one that
# isn't gets its settings.
run_lua '
plug("DP-2", "Apple Computer Inc ProDisplayXDR 0x0A110A08", { width = 5120, height = 2880, refresh_rate = 60, scale = 2, x = 0, y = 0 })
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 2, x = 2560, y = 0 })
load_module()
applied = {}
handlers["monitor.added"]({ name = "DP-2" })
check(#applied == 0, "leaves a monitor already running as saved alone")
handlers["monitor.added"]({ name = "eDP-1" })
check(#applied == 1 and applied[1].output == "eDP-1" and applied[1].scale == 1.6, "applies a returning monitor'"'"'s settings")
' || fail "monitor settings reapply only what differs when a monitor arrives"
pass "monitor settings reapply only what differs when a monitor arrives"

# GDK_SCALE follows the lowest scale, saved or running, rounded to a whole
# number and never below 1.
run_lua '
plug("DP-2", "Apple Computer Inc ProDisplayXDR 0x0A110A08", { width = 5120, height = 2880, refresh_rate = 60, scale = 2, x = 0, y = 0 })
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 1.6, x = 2560, y = 0 })
load_module()
check(env.GDK_SCALE == "2", "rounds the lowest scale, 1.6, to 2, got " .. tostring(env.GDK_SCALE))
' || fail "monitor settings set GDK_SCALE from the lowest scale"
printf '%s\t%s\t%s\t%s\n' "" "" "1.25" "LG Display 0x0804" >"$settings"
run_lua '
plug("DP-2", "Apple Computer Inc ProDisplayXDR 0x0A110A08", { width = 5120, height = 2880, refresh_rate = 60, scale = 2, x = 0, y = 0 })
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 1.25, x = 2560, y = 0 })
load_module()
check(env.GDK_SCALE == "1", "rounds 1.25 down to 1, got " .. tostring(env.GDK_SCALE))
' || fail "monitor settings round GDK_SCALE down"
pass "monitor settings set GDK_SCALE from the lowest scale"

# After a save, GDK_SCALE follows without any monitor being touched: the command
# that saved has already applied the change in its own order.
printf '%s\t%s\t%s\t%s\n' "1920x1200@60" "0x0" "1" "LG Display 0x0804" >"$settings"
run_lua '
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 2, x = 0, y = 0 })
load_module()
applied, env = {}, {}
o.monitor_settings.update_gdk_scale()
check(#applied == 0, "touches no monitor")
check(env.GDK_SCALE == "1", "sets GDK_SCALE from the saved scale, got " .. tostring(env.GDK_SCALE))
' || fail "monitor settings update GDK_SCALE without touching monitors"
pass "monitor settings update GDK_SCALE without touching monitors"

# A saved rotation goes with the rest, and a monitor already turned that way
# isn't turned again when it arrives.
printf '%s\t%s\t%s\t%s\t%s\n' "" "0x0" "1.5" "1" "Dell Inc. DELL U2723QE" >"$settings"
run_lua '
plug("DP-3", "Dell Inc. DELL U2723QE", { width = 3840, height = 2160, refresh_rate = 60, scale = 1.5, x = 0, y = 0, transform = 1 })
load_module()
check(#applied == 1 and applied[1].transform == 1, "applies the saved rotation")
applied = {}
handlers["monitor.added"]({ name = "DP-3" })
check(#applied == 0, "leaves a monitor already turned as saved alone")
' || fail "monitor settings apply a saved rotation"
pass "monitor settings apply a saved rotation"

# Switched off in monitors.lua, the saved settings are left alone entirely.
printf '%s\t%s\t%s\t%s\n' "1920x1200@60" "0x0" "1" "LG Display 0x0804" >"$settings"
run_lua '
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 2, x = 0, y = 0 })
reynard_monitor_panel_settings = false
load_module()
handlers["monitor.added"]({ name = "eDP-1" })
o.monitor_settings.update_gdk_scale()
check(#applied == 0 and env.GDK_SCALE == nil, "applies nothing with the panel'"'"'s choices off")
' || fail "monitor settings stay out of the way when switched off in monitors.lua"
pass "monitor settings stay out of the way when switched off in monitors.lua"

# Until something is saved, a scale in monitors.lua decides, GDK_SCALE included.
rm -f "$settings"
run_lua '
plug("eDP-1", "LG Display 0x0804", { width = 2880, height = 1800, refresh_rate = 120, scale = 2, x = 0, y = 0 })
rules = { { output = "", scale = 2 } }
load_module()
check(#applied == 0 and env.GDK_SCALE == nil, "applies nothing without saved settings")
' || fail "monitor settings leave monitors.lua alone until something is saved"
pass "monitor settings leave monitors.lua alone until something is saved"

# A monitor nobody chose a scale for starts at the one that suits it, and one a
# rule names a scale for keeps that, whether by connector, by description or for
# every monitor.
rm -f "$settings"
run_lua '
plug("eDP-1", "LG", { description = "LG Display", width = 1920, height = 1080, physical_width = 309, physical_height = 174, scale = 1, x = 0, y = 0 })
plug("DP-1", "Dell", { description = "Dell Inc. U2723QE 1", width = 3840, height = 2160, physical_width = 597, physical_height = 336, scale = 2, x = 1920, y = 0 })
rules = { { output = "", mode = "highrr", scale = "auto" } }
load_module()
check(#applied == 2 and applied[1].output == "eDP-1" and applied[1].scale == 1.25, "starts a 14 inch 1080p screen at 1.25")
check(applied[1].mode == "highrr", "keeps what the rule for every monitor says")
check(applied[2].output == "DP-1" and applied[2].scale == 1.5, "starts a 27 inch 4K monitor at 1.5")
applied = {}
monitors[2].scale = 1.5
handlers["monitor.added"]({ name = "DP-1" })
check(#applied == 0, "leaves a monitor already at its starting scale alone")
check(env.GDK_SCALE == nil, "leaves GDK_SCALE alone until a scale is chosen")

rules = { { output = "eDP-1", scale = 1 }, { output = "desc:Dell Inc. U2723QE", bitdepth = 10 } }
load_module()
check(#applied == 1 and applied[1].output == "desc:Dell Inc. U2723QE" and applied[1].scale == 1.5,
  "leaves a chosen scale alone, and adds to the rule a monitor has")
rules = { { output = "", scale = 1.6 } }
load_module()
check(#applied == 0, "a scale for every monitor is a choice for each")
' || fail "monitors start at the scale that suits them unless one was chosen"
pass "monitors start at the scale that suits them unless one was chosen"

# A rule for this monitor by name in the user's files wins over the panel, for
# what it sets, wherever in hyprland.lua it is. One for every monitor doesn't,
# and neither does "auto". The panel is told which choices wouldn't stay.
printf '%s\t%s\t%s\t%s\n' "1920x1080@60" "0x0" "2" "Dell Inc. U2723QE 1" >"$settings"
run_lua '
local dell = { description = "Dell Inc. U2723QE 1", width = 3840, height = 2160, scale = 1.5, x = 0, y = 0 }
plug("DP-1", "Dell Inc. U2723QE 1", dell)
rules = { { output = "", scale = 1.6 }, { output = "desc:Dell Inc. U2723QE", mode = "3840x2160@60", position = "auto", bitdepth = 10 } }
load_module()
local last = applied[#applied]
check(last.output == "DP-1" and last.scale == 2 and last.position == "0x0", "the panel decides what the rule leaves open")
check(last.bitdepth == 10 and last.mode == "3840x2160@60", "the rule keeps what it sets")
hl.monitor({ output = "DP-1", scale = 1.25 })
handlers["config.reloaded"]()
applied = {}
dell.width, dell.height, dell.scale = 3840, 2160, 1.25
handlers["monitor.added"]({ name = "DP-1" })
check(#applied == 0, "a rule at the end of hyprland.lua wins too")
-- From here on rules come from commands, which are no such rule.
hl.monitor({ output = "DP-1", position = "50x0" })
handlers["config.reloaded"]()
' || fail "a rule naming the monitor wins over the panel"
[[ $(<"$tmpdir/state/reynard/monitors/from-files") == $'DP-1\tbitdepth,mode,scale' ]] ||
  fail "the panel is told what the user's files decide" "$(<"$tmpdir/state/reynard/monitors/from-files")"
pass "a rule naming the monitor wins over the panel, which is told so"

# Color and the like go into the same rule, and one taken back, or chosen for
# the monitor that was on this connector before, is undone.
options="$tmpdir/state/reynard/monitors/options"
rm -f "$settings"
printf '%s\t%s\t%s\n' cm hdr "LG TV" bitdepth 10 "LG TV" vrr 2 "LG TV" nonsense 1 "LG TV" >"$options"
run_lua '
local options = "'"$options"'"
local tv = { description = "LG TV", width = 3840, height = 2160, scale = 2, x = 0, y = 0 }
plug("HDMI-A-1", "LG TV", tv)
rules = { { output = "", scale = 2 } }
load_module()
local last = applied[#applied]
check(last.cm == "hdr" and last.bitdepth == 10 and last.vrr == 2 and last.nonsense == nil, "applies what was chosen")
applied = {}
o.monitor_settings.apply(false)
check(#applied == 0, "once")
local file = io.open(options, "w") file:write("bitdepth\t10\tLG TV\n") file:close()
o.monitor_settings.apply(false)
last = applied[#applied]
check(last.cm == "srgb" and last.vrr == -1 and last.bitdepth == 10, "undoes what was taken back")
monitors = {}
plug("HDMI-A-1", "Projector", { description = "Projector", width = 1920, height = 1080, scale = 1, x = 0, y = 0 })
handlers["monitor.added"]({ name = "HDMI-A-1" })
check(applied[#applied].bitdepth == 8, "the next monitor on that connector starts afresh")
' || fail "color, depth and sync follow the monitor"
pass "color, depth and sync follow the monitor"

# A monitor turned off is off before it connects, and shows while no other does.
printf '%s\t%s\t%s\n' off DP-1 "Dell One 1" off DP-2 "Dell Two #2" >"$options"
run_lua '
local one = { description = "Dell One 1", width = 1920, height = 1080, scale = 1, x = 0, y = 0 }
local all = {}
hl.get_monitors = function(query) return query and query.all and all or monitors end
hl.timer = function(run) run() end
load_module()
local function off(output)
  local last
  for _, spec in ipairs(applied) do
    if spec.output == output and spec.disabled ~= nil then last = spec.disabled end
  end
  return last
end
check(off("desc:Dell One 1") == true and off("DP-2") == true, "off before anything connects")

one.name = "DP-1"
all = { one }
applied = {}
handlers["hyprland.start"]()
check(off("desc:Dell One 1") == false, "on when it is the only one")
applied, monitors = {}, { one }
o.monitor_settings.apply(false)
for _, spec in ipairs(applied) do check(spec.disabled ~= true, "and stays on") end

local laptop = { name = "eDP-1", description = "LG", width = 1920, height = 1080, scale = 1.25, x = 0, y = 0 }
all, monitors, applied = { one, laptop }, { one, laptop }, {}
handlers["monitor.added"]({ name = "eDP-1" })
check(off("desc:Dell One 1") == true, "off again once another shows")
all, monitors, applied = { one }, {}, {}
handlers["monitor.removed"]({ name = "eDP-1" })
check(off("desc:Dell One 1") == false, "and back when that one goes")
' || fail "a monitor that is off comes back rather than leave none showing"
pass "a monitor that is off comes back rather than leave none showing"

# A mirror names the connector the other monitor is on now, and waits for it.
printf '%s\t%s\t%s\n' mirror "LG Display" "Projector" >"$options"
run_lua '
local projector = { description = "Projector", width = 1920, height = 1080, scale = 1, x = 0, y = 0 }
plug("HDMI-A-1", "Projector", projector)
rules = { { output = "", scale = 1 } }
load_module()
for _, spec in ipairs(applied) do check(spec.mirror == nil, "nothing to mirror yet") end
applied = {}
plug("eDP-2", "LG Display", { description = "LG Display", width = 1920, height = 1080, scale = 1, x = 1920, y = 0 })
o.monitor_settings.apply(false)
check(applied[1].output == "HDMI-A-1" and applied[1].mirror == "eDP-2", "mirrors it where it is")
' || fail "a mirror follows the monitor it shows"
pass "a mirror follows the monitor it shows"

# The command that writes them: each monitor's choices are its own, one can be
# taken back, and nothing that isn't a choice gets into the file.
mkdir -p "$tmpdir/bin"
cat >"$tmpdir/bin/hyprctl" <<'STUB'
#!/bin/bash
if [[ $1 == "monitors" ]]; then
  cat "$MONITORS"
fi
STUB
chmod +x "$tmpdir/bin/hyprctl"
export MONITORS="$tmpdir/monitors.json" XDG_STATE_HOME="$tmpdir/state"
echo '[{"id":0,"name":"DP-1","description":"Dell 1","disabled":false,"mirrorOf":"none","hardwareDetails":{"hdr":true,"chroma":true}},
  {"id":1,"name":"HDMI-A-1","description":"LG TV","disabled":false,"mirrorOf":"none"}]' >"$MONITORS"
rm -f "$options" "$tmpdir/state/reynard/monitors/workspaces"
display() { PATH="$tmpdir/bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-display" "$@"; }

display set DP-1 hdr=on sync=fullscreen
display set HDMI-A-1 depth=10 brightness=1.2
display set DP-1 sync=default white=200
[[ $(sort "$options") == $'bitdepth\t10\tDell 1\nbitdepth\t10\tLG TV\ncm\thdredid\tDell 1\nsdr_max_luminance\t200\tDell 1\nsdrbrightness\t1.2\tLG TV' ]] ||
  fail "choices are kept for each monitor" "$(<"$options")"
before=$(<"$options")
for bad in "sync=7" "white=9999" 'color=hdr"})' "depth" $'curve=srgb\tx' "scale=2"; do
  if display set DP-1 "$bad" 2>/dev/null; then
    fail "refuses $bad"
  fi
done
if display set 'DP-1" })' depth=10 2>/dev/null; then
  fail "refuses a monitor that isn't there"
fi
[[ $(<"$options") == "$before" ]] || fail "a refused choice changes nothing"

display remember
display off HDMI-A-1
display main HDMI-A-1
display undo
[[ $(<"$options") == "$before" && ! -e $tmpdir/state/reynard/monitors/main ]] || fail "undo puts back what there was" "$(<"$options")"
jq '.[1].disabled = true' "$MONITORS" >"$MONITORS.next" && mv "$MONITORS.next" "$MONITORS"
if display off DP-1 2>/dev/null || display mirror DP-1 HDMI-A-1 2>/dev/null; then
  fail "the last monitor showing something stays as it is"
fi
pass "choices for a monitor are kept apart, checked and undone"
