#!/bin/bash

set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/base-test.sh"

require_command lua

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

stub_dir="$tmpdir/bin"
home_dir="$tmpdir/home"
log_file="$tmpdir/hyprctl.log"
mkdir -p "$stub_dir" "$home_dir"

cat >"$stub_dir/hyprctl" <<'EOF'
#!/bin/bash

if [[ $1 == "activeworkspace" && -n $HYPRCTL_BROKEN ]]; then
  printf '{}\n'
elif [[ $1 == "activeworkspace" ]]; then
  printf '{"id":%s,"tiledLayout":"%s"}\n' "${HYPRCTL_WS_ID:-3}" "${HYPRCTL_TILED_LAYOUT:-dwindle}"
else
  printf '%s\n' "$*" >>"$HYPRCTL_LOG"

  if [[ $1 == "eval" && -n $HYPRCTL_EVAL_FAILS ]]; then
    exit 7
  fi
fi
EOF
chmod +x "$stub_dir/hyprctl"

cat >"$stub_dir/reynard-notification-send" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$NOTIFICATION_LOG"
[[ " $* " == *" -p "* ]] && echo 42
exit 0
EOF
chmod +x "$stub_dir/reynard-notification-send"

# The toggle asks the bar to show the new layout; never reach a live shell.
cat >"$stub_dir/reynard-shell" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$NOTIFICATION_LOG"
EOF
chmod +x "$stub_dir/reynard-shell"

layout_file="$home_dir/.local/state/reynard/workspace-layouts/3.lua"
notification_log="$tmpdir/notifications.log"

# XDG_STATE_HOME is named explicitly rather than left to be inherited: a machine
# that sets it would otherwise have its real saved layouts written over by these
# runs. It is the value the command would derive from this HOME anyway, and a
# case that needs another one passes its own, which env applies last.
toggle() {
  env HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" \
    HYPRCTL_LOG="$log_file" NOTIFICATION_LOG="$notification_log" \
    PATH="$stub_dir:$ROOT/bin:$PATH" "$@" "$ROOT/bin/reynard-hyprland-workspace-layout-toggle"
}

toggle_back() {
  env HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" \
    HYPRCTL_LOG="$log_file" NOTIFICATION_LOG="$notification_log" \
    PATH="$stub_dir:$ROOT/bin:$PATH" "$ROOT/bin/reynard-hyprland-workspace-layout-toggle" "$@"
}

saved_mode() {
  sed -n 's/.*mode = "\([a-z]*\)".*/\1/p' "$layout_file" 2>/dev/null
}

applied() {
  grep -Fx "eval o.workspace_mode({ workspace = \"3\", mode = \"$1\" })" "$log_file" >/dev/null
}

# Nothing saved yet, so the cycle starts from the layout Hyprland reports.
: >"$notification_log"
toggle
[[ -f $layout_file ]] || fail "workspace layout toggle saves the selected mode"
[[ $(saved_mode) == "floating" ]] || fail "dwindle cycles to floating" "saved: $(cat "$layout_file")"
applied floating || fail "floating is applied immediately" "$(cat "$log_file")"
grep -q "set to floating" "$notification_log" ||
  fail "the new mode is announced" "$(cat "$notification_log")"
grep -qx -- "-q reynard.workspaces refresh" "$notification_log" ||
  fail "the bar is asked to show the new layout" "$(cat "$notification_log")"
grep -qx -- "-q reynard.dock refresh" "$notification_log" ||
  fail "the dock is asked to follow the new layout" "$(cat "$notification_log")"
if grep -q "could not be saved" "$notification_log"; then
  fail "a saved mode is announced as saved" "$(cat "$notification_log")"
fi
pass "dwindle cycles to floating"

# The saved file is what carries the mode from here: floating is not a tiled
# layout, so Hyprland could never report it back. It still reports a tiled
# layout underneath a floating workspace, so a toggle that trusted the
# compositor here would cycle to floating again and never reach scrolling.
toggle
[[ $(saved_mode) == "scrolling" ]] || fail "floating cycles to scrolling" "saved: $(cat "$layout_file")"
applied scrolling || fail "scrolling is applied immediately" "$(cat "$log_file")"
pass "floating cycles to scrolling"

# The apply matters as much as the file: without it the saved mode says dwindle
# while the screen stays scrolling.
toggle
[[ $(saved_mode) == "orbit" ]] || fail "scrolling cycles to orbit" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "grid" ]] || fail "orbit cycles to grid" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "atlas" ]] || fail "grid cycles to atlas" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "canvas" ]] || fail "atlas cycles to canvas" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "deck" ]] || fail "canvas cycles to deck" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "duo" ]] || fail "deck cycles to duo" "saved: $(cat "$layout_file")"
toggle
[[ $(saved_mode) == "zones" ]] || fail "duo cycles to zones" "saved: $(cat "$layout_file")"
toggle
[[ ! -e $layout_file ]] || fail "zones cycles back to dwindle, the default, which the workspace follows again" "saved: $(cat "$layout_file")"
applied dwindle || fail "dwindle is applied immediately" "$(cat "$log_file")"
pass "the cycle goes through orbit, grid, atlas, canvas, deck, duo and zones, back to dwindle"

# Super + Alt + L walks the same cycle the other way.
toggle_back back
[[ $(saved_mode) == "zones" ]] || fail "back from dwindle is zones" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "duo" ]] || fail "back from zones is duo" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "deck" ]] || fail "back from duo is deck" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "canvas" ]] || fail "back from deck is canvas" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "atlas" ]] || fail "back from canvas is atlas" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "grid" ]] || fail "back from atlas is grid" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "orbit" ]] || fail "back from grid is orbit" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "scrolling" ]] || fail "back from orbit is scrolling" "saved: $(cat "$layout_file")"
toggle_back back
[[ $(saved_mode) == "floating" ]] || fail "back from scrolling is floating" "saved: $(cat "$layout_file")"
toggle_back back
[[ ! -e $layout_file ]] || fail "back from floating is dwindle, the default" "saved: $(cat "$layout_file")"
if toggle_back sideways 2>/dev/null; then
  fail "an unknown direction is refused"
fi
[[ ! -e $layout_file ]] || fail "a refused direction changes nothing" "saved: $(cat "$layout_file")"
pass "the layout cycles backwards too"

# A named layout is gone to directly, as the dock's Layout menu asks, and one
# the workspace already has applies nothing.
toggle_back floating
[[ $(saved_mode) == "floating" ]] || fail "a named layout is set directly" "saved: $(cat "$layout_file")"
: >"$log_file"
toggle_back floating
if grep -q "eval o.workspace_mode" "$log_file"; then
  fail "the layout a workspace already has is not applied again" "$(cat "$log_file")"
fi
toggle_back dwindle
[[ ! -e $layout_file ]] || fail "a named layout that is the default is followed, not saved" "saved: $(cat "$layout_file")"
pass "a named layout is set directly"

# The picker has already applied the layout, so Hyprland may report it as the
# current one, and by now another workspace may be shown.
: >"$log_file"
env HYPRCTL_WS_ID=7 HYPRCTL_TILED_LAYOUT=grid HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" HYPRCTL_LOG="$log_file" \
  NOTIFICATION_LOG="$notification_log" PATH="$stub_dir:$ROOT/bin:$PATH" "$ROOT/bin/reynard-hyprland-workspace-layout-toggle" grid --applied 3
[[ $(saved_mode) == "grid" ]] || fail "a layout the picker applied is saved for its workspace" "saved: $(cat "$layout_file")"
if grep -q "eval o.workspace_mode" "$log_file"; then
  fail "a layout the picker applied is not applied again" "$(cat "$log_file")"
fi
rm -f "$layout_file"
pass "a layout the picker applied is saved for its workspace"

# Cycling onto the default forgets the workspace's own layout, so it follows a
# later change of the default too; any other layout is saved as its own.
printf 'o.workspace_mode({ default = "floating" })\n' >"${layout_file%/*}/default.lua"
printf 'o.workspace_mode({ workspace = "3", mode = "dwindle" })\n' >"$layout_file"
: >"$log_file"
toggle
[[ ! -e $layout_file ]] || fail "cycling onto the default forgets the workspace's own layout" "saved: $(cat "$layout_file")"
applied floating || fail "the default layout is still applied at once" "$(cat "$log_file")"
toggle
[[ $(saved_mode) == "scrolling" ]] || fail "cycling on from the default saves the next layout" "saved: $(cat "$layout_file" 2>&1)"
rm -f "${layout_file%/*}/default.lua"
pass "a workspace cycled onto the default follows it again"

# Files written before floating existed name a layout rather than a mode.
: >"$log_file"
printf 'hl.workspace_rule({ workspace = "3", layout = "scrolling" })\n' >"$layout_file"
toggle HYPRCTL_TILED_LAYOUT=scrolling
[[ $(saved_mode) == "orbit" ]] ||
  fail "a saved layout from before floating cycles on from the layout it named" "saved: $(cat "$layout_file")"
applied orbit || fail "the mode after a legacy layout is applied" "$(cat "$log_file")"
pass "a saved layout from before floating cycles on from the layout it named"

# A mode that did not apply must not be restored at the next login, and must not
# be announced as though it had been.
printf 'o.workspace_mode({ workspace = "3", mode = "scrolling" })\n' >"$layout_file"
: >"$notification_log"
toggle HYPRCTL_EVAL_FAILS=1
[[ $(saved_mode) == "scrolling" ]] ||
  fail "a mode that failed to apply is not saved" "saved: $(cat "$layout_file")"
grep -q "needs a Hyprland reload" "$notification_log" ||
  fail "a mode that failed to apply says so" "$(cat "$notification_log")"
if grep -q "set to" "$notification_log"; then
  fail "a mode that failed to apply is announced as set" "$(cat "$notification_log")"
fi
pass "a mode that failed to apply is neither saved nor announced as set"

# The mode is on screen but nothing will bring it back, and the next press reads
# the mode from the file that was not written, so it cannot count as set. A
# regular file where the state directory belongs fails mkdir for any user,
# including root.
blocked="$tmpdir/blocked"
printf 'not a directory\n' >"$blocked"
: >"$log_file"
: >"$notification_log"
toggle XDG_STATE_HOME="$blocked" 2>/dev/null
applied floating || fail "the mode is still applied when it cannot be saved" "$(cat "$log_file")"
grep -q "could not be saved" "$notification_log" ||
  fail "a mode that could not be saved says so" "$(cat "$notification_log")"
pass "a mode that applied but could not be saved says so"

# A named workspace reports a negative id, and Hyprland reads a leading "-" as a
# selector relative to the current workspace: acting on one reconfigures
# workspace 1 rather than the workspace the user is looking at.
: >"$log_file"
if toggle HYPRCTL_WS_ID=-1337 2>/dev/null; then
  fail "workspace layout toggle exits nonzero on a named workspace"
fi
if grep -q "workspace_mode" "$log_file"; then
  fail "workspace layout toggle applies nothing for a named workspace" "$(cat "$log_file")"
fi
if [[ -f $home_dir/.local/state/reynard/workspace-layouts/-1337.lua ]]; then
  fail "workspace layout toggle does not persist a mode for a named workspace"
fi
pass "workspace layout toggle leaves a named workspace alone"

if toggle HYPRCTL_BROKEN=1 2>/dev/null; then
  fail "workspace layout toggle exits nonzero without a workspace id"
fi
if [[ -f $home_dir/.local/state/reynard/workspace-layouts/null.lua ]]; then
  fail "workspace layout toggle does not persist a mode without a workspace id"
fi
pass "workspace layout toggle ignores broken hyprctl output"

# A state home somewhere else has to work end to end: the shell writes there and
# Hyprland loads from there. Saving to one place and restoring from another is a
# mode that silently never comes back. Two presses, past floating and on to
# scrolling: a tiled layout the probe below reads back as a workspace rule.
state_home="$tmpdir/state"
toggle XDG_STATE_HOME="$state_home"
toggle XDG_STATE_HOME="$state_home"
[[ -f $state_home/reynard/workspace-layouts/3.lua ]] ||
  fail "workspace layout toggle honours XDG_STATE_HOME"

# A decoy of the same name under the home directory, saying something else. The
# loader lists the custom state home but loads by module name, so without the
# search path it finds this one and the mode restored is the wrong one.
printf 'hl.workspace_rule({ workspace = "3", layout = "dwindle" })\n' >"$layout_file"

xdg_probe="$tmpdir/xdg-probe.lua"
cat >"$xdg_probe" <<'LUA'
local applied = {}

hl = {
  workspace_rule = function(rule)
    table.insert(applied, rule)
  end,
  get_workspace_windows = function()
    return {}
  end,
  get_windows = function()
    return {}
  end,
  dispatch = function() end,
  dsp = { window = { float = function(spec) return spec end, tag = function(spec) return spec end } },
  on = function() end,
  timer = function() end,
  get_active_workspace = function() return { id = 3 } end,
  get_config = function() end,
  config = function() end,
  plugin = { load = function() end },
}

dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
require("default.hypr.helpers")
require("default.hypr.workspace-layouts")

assert(#applied == 1, "a mode saved under XDG_STATE_HOME was not restored")
assert(applied[1].workspace == "3", "the restored mode named the wrong workspace")
assert(applied[1].layout == "scrolling", "the restored mode was not the one saved")
LUA

if ! HOME="$home_dir" XDG_STATE_HOME="$state_home" XDG_RUNTIME_DIR="$home_dir" REYNARD_PATH="$ROOT" lua "$xdg_probe"; then
  fail "a mode saved under XDG_STATE_HOME is restored from there"
fi
pass "workspace layout toggle saves and restores through XDG_STATE_HOME"

printf 'o.workspace_mode({ workspace = "3", mode = "floating" })\n' >"$layout_file"

lua_script="$tmpdir/workspace-modes.lua"

cat >"$lua_script" <<'LUA'
local workspace_rules = {}
local subscriptions = {}
local queried = {}
local all = {}
local placed = {}
local config = { ["general.resize_on_border"] = false, ["decoration.shadow.enabled"] = true }

local function window(address, options)
  options = options or {}

  local created = {
    address = address,
    floating = options.floating or false,
    pinned = options.pinned or false,
    group = options.group,
    tags = {},
    at = { x = 0, y = 0 },
    size = { x = 1280, y = 720 },
    workspace = { id = options.workspace or 3 },
  }

  table.insert(all, created)

  return created
end

local function has_tag(target, tag)
  for _, held in ipairs(target.tags) do
    if held == tag then
      return true
    end
  end

  return false
end

-- Two plain windows, one already floating on its own account, and a group whose
-- members float together the way Hyprland floats a group target.
local tiled = window("0xA")
local already = window("0xB", { floating = true })
local grouped = window("0xC", { group = "g" })
local partner = window("0xD", { group = "g" })
local pinned = window("0x12")

hl = {
  workspace_rule = function(rule)
    table.insert(workspace_rules, rule)
  end,
  get_workspace_windows = function(selector)
    table.insert(queried, tostring(selector))

    local found = {}
    for _, candidate in ipairs(all) do
      if tostring(candidate.workspace.id) == tostring(selector) then
        table.insert(found, candidate)
      end
    end

    return found
  end,
  get_windows = function(filter)
    local found = {}
    for _, candidate in ipairs(all) do
      if filter and filter.tag and has_tag(candidate, filter.tag) then
        table.insert(found, candidate)
      end
    end

    return found
  end,
  dispatch = function(action)
    local target = action.window

    if action.kind == "place" then
      table.insert(placed, target)
    elseif action.tag then
      local name = action.tag:sub(2)

      if action.tag:sub(1, 1) == "+" then
        if not has_tag(target, name) then
          table.insert(target.tags, name)
        end
      else
        for index, held in ipairs(target.tags) do
          if held == name then
            table.remove(target.tags, index)
            break
          end
        end
      end
    else
      -- Floating a grouped window takes the rest of its group with it.
      for _, candidate in ipairs(all) do
        if candidate == target or (target.group and candidate.group == target.group) then
          candidate.floating = action.action == "on"
        end
      end
    end
  end,
  dsp = {
    window = {
      float = function(spec) return spec end,
      tag = function(spec) return spec end,
      resize = function(spec) spec.kind = "place" return spec end,
      center = function(spec) spec.kind = "place" return spec end,
      move = function(spec) spec.kind = "place" return spec end,
    },
  },
  on = function(event, callback)
    subscriptions[event] = subscriptions[event] or {}
    table.insert(subscriptions[event], callback)
  end,
  -- The move handler waits for the move to land; here it lands at once.
  timer = function(callback) callback() end,
  get_active_workspace = function() return { id = 3 } end,
  get_config = function(key) return config[key] end,
  config = function(values)
    for section, options in pairs(values) do
      for key, value in pairs(options) do
        config[section .. "." .. key] = value
      end
    end
  end,
  window_rule = function() end,
  plugin = { load = function() end },
}

dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
require("default.hypr.helpers")
-- It listens to the same events, for something else.
require("default.hypr.session").set_up = function() end
require("default.hypr.reopen").set_up = function() end
require("default.hypr.workspace-layouts")

local CLAIMED = "reynard-mode-floated"

-- Floating is not a layout, so the saved file must not have asked Hyprland for
-- one by that name: Hyprland takes an unknown layout in silence and falls back
-- to dwindle.
assert(#workspace_rules == 0, "floating asked Hyprland for a layout")

-- The windows of the workspace the file named, not of some other one.
assert(#queried == 1 and queried[1] == "3", "the wrong workspace was queried: " .. table.concat(queried, ","))

assert(tiled.floating == true, "the tiled window was not floated")
assert(has_tag(tiled, CLAIMED), "the window the mode floated was not claimed")
assert(already.floating == true, "the already floating window changed")
assert(not has_tag(already, CLAIMED), "a window floating on its own account was claimed")

-- Every member of a group is claimed. Floating one floats them all, so claiming
-- as it goes would find the rest already floating and leave them unclaimed.
assert(grouped.floating == true and partner.floating == true, "the group was not floated")
assert(has_tag(grouped, CLAIMED) and has_tag(partner, CLAIMED), "a group member went unclaimed")

-- One handler each: subscribing on every call would float a window as many
-- times as the mode has ever been set.
assert(#subscriptions["window.open"] == 1, "window.open subscribed more than once")
assert(#subscriptions["window.move_to_workspace"] == 1, "moves subscribed more than once")

local opened = subscriptions["window.open"][1]
local moved = subscriptions["window.move_to_workspace"][1]

-- A window opening on a floating workspace floats; one that arrives floating
-- already is left alone, so the mode never claims it.
local fresh = window("0xE")
opened(fresh)
assert(fresh.floating == true, "a window opened on a floating workspace stayed tiled")
assert(has_tag(fresh, CLAIMED), "a window opened into the mode was not claimed")

local own_rule = window("0xF", { floating = true })
opened(own_rule)
assert(not has_tag(own_rule, CLAIMED), "a window with its own float rule was claimed")

-- A window carried onto a floating workspace never had that workspace's mode
-- applied to it.
local carried = window("0x10", { workspace = 4 })
moved(carried, { id = 3 })
assert(carried.floating == true, "a window carried onto a floating workspace stayed tiled")

-- Carried on to a tiled workspace, the mode gives back what it took.
carried.workspace.id = 5
moved(carried, { id = 5 })
assert(carried.floating == false, "a window the mode floated stayed floating on a tiled workspace")
assert(not has_tag(carried, CLAIMED), "a window the mode gave back is still claimed")

-- A window floating on its own account keeps floating wherever it goes.
moved(own_rule, { id = 5 })
assert(own_rule.floating == true, "a window floating on its own account was tiled by a move")

-- Carried between two floating workspaces it stays claimed, so the workspace it
-- ends on can still give it back.
o.workspace_mode({ workspace = "6", mode = "floating" })
tiled.workspace.id = 6
moved(tiled, { id = 6 })
assert(tiled.floating == true, "a window moved between floating workspaces was tiled")
assert(has_tag(tiled, CLAIMED), "a window moved between floating workspaces lost its claim")

o.workspace_mode({ workspace = "6", mode = "dwindle" })
assert(tiled.floating == false, "the workspace a claimed window moved to could not give it back")

-- A pinned window was put above everything on purpose, and tiling it would unpin
-- it too, so the mode leaves it where the user put it.
assert(has_tag(pinned, CLAIMED), "the window to be pinned was never claimed")
pinned.pinned = true

-- Ending the mode tiles what the mode claimed, and only that.
o.workspace_mode({ workspace = "3", mode = "dwindle" })
assert(#workspace_rules == 2, "leaving floating did not set a layout")
assert(workspace_rules[2].layout == "dwindle")
assert(workspace_rules[2].workspace == "3", "the layout was applied to the wrong workspace")
assert(grouped.floating == false, "the window the mode floated was left floating")
assert(already.floating == true, "a window floating on its own account was tiled by the mode ending")
assert(partner.floating == false, "a group member the mode floated was left floating")
assert(pinned.floating == true, "a pinned window was tiled by the mode ending")
assert(has_tag(pinned, CLAIMED), "a pinned window lost the claim that returns it once unpinned")

-- Still one handler each after a second mode: the count above was taken before
-- this call, so only a check on this side catches subscribing every time.
assert(#subscriptions["window.open"] == 1, "window.open subscribed again on the next mode")
assert(#subscriptions["window.move_to_workspace"] == 1, "moves subscribed again on the next mode")

-- The workspace is tiled now, so nothing opening on it should float.
local after = window("0x11")
opened(after)
assert(after.floating == false, "a window opened after the mode ended was floated")

-- Scrolling is a layout like dwindle, and has to reach Hyprland as one.
o.workspace_mode({ workspace = "3", mode = "scrolling" })
assert(workspace_rules[#workspace_rules].layout == "scrolling", "scrolling was not applied as a layout")
assert(workspace_rules[#workspace_rules].workspace == "3")
LUA

# Lua 5.5 exits 0 when a script that failed came in on stdin, so a heredoc piped
# straight into lua reports every assertion above as passing. Run it as a file.
# XDG_STATE_HOME is named here for the same reason the toggle helper names it:
# the loader reads the saved modes from paths.state_home, so a machine that
# exports it would load its own saved layouts instead of the fixture below.
if ! HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" REYNARD_PATH="$ROOT" \
  lua "$lua_script"; then
  fail "a saved floating mode floats the workspace without inventing a layout"
fi
pass "a saved floating mode floats the workspace without inventing a layout"

# A layout change replaces the last layout notification rather than stacking
# another under it.
: >"$notification_log"
toggle
toggle
[[ $(grep -c -- "-r 42 " "$notification_log") -ge 1 ]] ||
  fail "a layout change replaces the last layout notification" "$(cat "$notification_log")"
pass "layout changes replace a single notification"

# The notification calls dwindle tiling, as the menu and the bar do.
printf 'o.workspace_mode({ workspace = "3", mode = "zones" })\n' >"$layout_file"
: >"$notification_log"
toggle
grep -q "set to tiling" "$notification_log" && ! grep -q "dwindle" "$notification_log" ||
  fail "the notification calls dwindle tiling" "$(cat "$notification_log")"
pass "the notification calls dwindle tiling"

# Orbit and Grid place the windows themselves, so nothing but this catches two
# of them overlapping, a hole between them, or a side dragged over the center.
REYNARD_PATH="$ROOT" HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA' || fail "orbit and grid fill the screen"
dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
local layouts = require("default.hypr.layouts")

local function check_filled(name, count, area, saved)
  local where = string.format("%s, %d windows on %dx%d", name, count, area.w, area.h)
  local tiles = layouts[name](count, area, saved)
  local covered = 0
  assert(#tiles == count, where .. ": a window has no place")
  for i, a in ipairs(tiles) do
    assert(a.w > 50 and a.h > 50, where .. ": a window is squeezed away")
    assert(a.x > area.x - 1 and a.x + a.w < area.x + area.w + 1, where .. ": a window sticks out")
    covered = covered + a.w * a.h
    for j = i + 1, count do
      local b = tiles[j]
      local apart = a.x + a.w < b.x + 1 or b.x + b.w < a.x + 1 or a.y + a.h < b.y + 1 or b.y + b.h < a.y + 1
      assert(apart, where .. ": two windows overlap")
    end
  end
  assert(math.abs(covered / (area.w * area.h) - 1) < 0.001, where .. ": there is a hole")
  return tiles
end

local laptop = { x = 10, y = 36, w = 1580, h = 954 }
-- As a much larger screen could have saved them.
local dragged = { left = 0.9, right = 0.9, top = 0.01, bottom = 0.9, ["left-2-1"] = 0.99 }
for _, area in ipairs({ laptop, { x = 0, y = 0, w = 1000, h = 1600 }, { x = 0, y = 0, w = 5120, h = 1440 } }) do
  for count = 1, 10 do
    check_filled("grid", count, area, {})
    check_filled("orbit", count, area, {})
    check_filled("orbit", count, area, dragged)
  end
end

-- One window in the middle, and the rest left, right, below and above it.
local center, left, right, below, above = table.unpack(check_filled("orbit", 5, laptop, {}))
assert(left.x < center.x and right.x > center.x, "the second and third windows are not beside the center")
assert(below.y > center.y and above.y < center.y, "the fourth and fifth windows are not below and above the center")
for _, planet in ipairs({ left, right, below, above }) do
  assert(planet.w * planet.h <= center.w * center.h, "a planet is bigger than the center")
end
LUA
pass "orbit and grid fill the screen without overlapping"

# A window lost off the edge of an Atlas can't be seen, so nothing but this
# catches two in one cell, a gap that can't be crossed, or a view of nothing.
REYNARD_PATH="$ROOT" HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA' || fail "atlas keeps every window within reach"
dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
local atlas = require("default.hypr.atlas")
local area = { x = 10, y = 36, w = 1580, h = 954 }
local state, ids, opened = atlas.new_state(), {}, 0
local directions = { "l", "r", "u", "d" }

math.randomseed(1)
for step = 1, 3000 do
  local what = #ids == 0 and 1 or #ids > 12 and 2 or math.random(5)
  if what == 1 then
    opened = opened + 1
    table.insert(ids, "w" .. opened)
    atlas.sync(state, ids, state.at)
    assert(state.at == "w" .. opened, "the view doesn't go to a new window")
  elseif what == 2 then
    table.remove(ids, math.random(#ids))
    atlas.sync(state, ids, nil)
  elseif what == 3 then
    atlas.resize_band(state, "col", state.cells[state.at].col, math.random())
  else
    state.at = ids[math.random(#ids)]
    atlas.shift(state, state.at, directions[math.random(4)])
  end

  local taken, boxes = {}, atlas.boxes(state, area)
  for id, cell in pairs(state.cells) do
    local place = cell.col .. "," .. cell.row
    assert(not taken[place], "two windows share a cell")
    taken[place] = true
    assert(boxes[id].w > 100 and boxes[id].h > 100, "a window is squeezed away")
  end
  if #ids > 0 then
    local box = boxes[state.at]
    assert(box.x >= area.x and box.x + box.w <= area.x + area.w, "the window in use is off the side")
    assert(box.y >= area.y and box.y + box.h <= area.y + area.h, "the window in use is off the top or bottom")
    local reached, queue = { [state.at] = true }, { state.at }
    for _, id in ipairs(queue) do
      for _, direction in ipairs(directions) do
        local other = atlas.neighbour(state, state.cells[id], direction)
        if other and not reached[other] then
          reached[other] = true
          table.insert(queue, other)
        end
      end
    end
    assert(#queue == #ids, "the arrow keys can't reach every window")
  end
end
LUA
pass "atlas keeps every window within reach"

REYNARD_PATH="$ROOT" HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA' || fail "atlas puts apps back where they were, in whatever order they open"
package.path = os.getenv("REYNARD_PATH") .. "/?.lua;" .. package.path
local atlas = require("default.hypr.atlas")
local before = { a = "1,1", b = "2,1", c = "3,1", d = "2,2", e = "4,3", f = "1,3" }

math.randomseed(2)
for _ = 1, 200 do
  local state, waiting, names, ids = atlas.new_state(), {}, {}, {}
  for name, place in pairs(before) do
    local col, row = place:match("(%d),(%d)")
    table.insert(waiting, { id = "w" .. name, col = tonumber(col), row = tonumber(row), col_share = tonumber(col) / 10 })
    table.insert(names, math.random(#names + 1), name)
  end
  for _, name in ipairs(names) do
    table.insert(ids, "w" .. name)
    atlas.sync(state, ids, ids[1], nil, function(id, fits)
      for index, place in ipairs(waiting) do
        if place.id == id and fits(place) then
          return table.remove(waiting, index)
        end
      end
    end)
  end
  for name, place in pairs(before) do
    local cell = state.cells["w" .. name]
    assert(cell.col .. "," .. cell.row == place, name .. " came back to " .. cell.col .. "," .. cell.row)
    assert(state.col[cell.col] == cell.col / 10, "a column lost its width")
  end
  assert(#waiting == 0, "a place is still kept for a window that is back")
end
LUA
pass "atlas puts apps back where they were, in whatever order they open"

# Windows of any size opened on a canvas from anywhere: none covers another, and
# the arrow keys get from each one to every other.
REYNARD_PATH="$ROOT" HOME="$home_dir" XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA'
dofile(os.getenv("REYNARD_PATH") .. "/default/hypr/bootstrap.lua")
local canvas = require("default.hypr.canvas")
math.randomseed(7)
local area = { x = 0, y = 30, w = 1600, h = 970 }
for round = 1, 150 do
  local boxes = {}
  for id = 1, math.random(2, 12) do
    local w, h = math.random(200, 1500), math.random(150, 900)
    local spot = canvas.free_spot(boxes, w, h, math.random(-3000, 3000), math.random(-3000, 3000), area)
    assert(spot, "no room for a window on an endless canvas")
    for other, box in pairs(boxes) do
      assert(spot.x >= box.x + box.w or box.x >= spot.x + w or spot.y - 30 >= box.y + box.h or box.y - 30 >= spot.y + h,
        "round " .. round .. ": window " .. id .. " covers " .. other)
    end
    boxes[id] = { x = spot.x, y = spot.y, w = w, h = h }
  end
  for from in pairs(boxes) do
    local seen, queue = { [from] = true }, { from }
    while #queue > 0 do
      local id = table.remove(queue)
      for _, direction in ipairs({ "l", "r", "u", "d" }) do
        local other = canvas.neighbour(boxes, id, direction)
        if other and not seen[other] then
          seen[other] = true
          table.insert(queue, other)
        end
      end
    end
    for id in pairs(boxes) do
      assert(seen[id], "round " .. round .. ": the arrows never get from " .. from .. " to " .. id)
    end
  end
end
LUA
pass "canvas windows never cover each other and stay within reach"

lua - <<'LUA' || fail "duo's arrows reach every window"
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
local duo = require("default.hypr.duo")
for _, area in ipairs({ { x = 0, y = 30, w = 1600, h = 970 }, { x = 0, y = 0, w = 900, h = 1600 } }) do
  local upright = area.h > area.w
  for count = 2, 8 do
    local tiles = duo.arrange(count, area, {})
    for index = 3, count do
      assert(tiles[index] == tiles[2], "tabs don't share a box")
    end
    assert(tiles[1].w * tiles[1].h + tiles[2].w * tiles[2].h == area.w * area.h, "the sides don't fill the screen")
    for _, others in ipairs({ false, true }) do
      for from = 1, count do
        local seen, queue = { [from] = true }, { from }
        while #queue > 0 do
          local index = table.remove(queue)
          for _, direction in ipairs({ "l", "r", "u", "d" }) do
            local to = duo.beside(index, 2, count, direction, upright, others)
            if to and not seen[to] then
              seen[to] = true
              table.insert(queue, to)
            end
          end
        end
        for index = 1, count do
          assert(seen[index], "the arrows never get from " .. from .. " to " .. index .. " of " .. count)
        end
      end
    end
  end
end
LUA
pass "duo's arrows reach every window, and its tabs share a box"

mkdir -p "$home_dir/.local/state/reynard/sessions"
printf 'session\tid=older\ndesk\tworkspace=6\tx=500\ty=0\nwindow\tclass=notes\ton=zones\tworkspace=1\tset=studio\tareas=3\nwindow\tclass=editor\ton=zones\tworkspace=1\tset=studio\tareas=1+2\nwindow\tclass=paint\ton=canvas\tworkspace=6\tx=-40\ty=70\nwindow\tclass=mail\tworkspace=2\nwaiting\tclass=gone\ton=zones\tworkspace=1\tset=studio\tareas=2\tage=3\n' >"$home_dir/.local/state/reynard/sessions/now"
HYPRLAND_INSTANCE_SIGNATURE=newer XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA' || fail "the next session has the places windows had"
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
local DIR = os.getenv("XDG_STATE_HOME") .. "/reynard/sessions/"
local FILE = DIR .. "now"
local function read(path)
  local file = io.open(path)
  local text = file and file:read("a") or ""
  if file then
    file:close()
  end
  return text
end

local windows, handlers, timers = {}, {}, {}
hl = {
  get_windows = function() return windows end,
  on = function(event, handler) handlers[event] = handler end,
  -- What runs in the windows is looked up 5 s later, and is not what this is about.
  timer = function(run, how)
    if how.timeout ~= 5000 then
      table.insert(timers, run)
    end
  end,
}
local function run_timers()
  local due = timers
  timers = {}
  for _, run in ipairs(due) do
    run()
  end
end
local function window(class, workspace, order)
  return {
    address = "0x" .. class, initial_class = class, mapped = true, focus_history_id = order,
    workspace = { id = workspace, name = tostring(workspace) }, at = { x = 10, y = 20 }, size = { x = 300, y = 200 },
  }
end

local function start()
  package.loaded["default.hypr.session"] = nil
  local session = require("default.hypr.session")
  session.set_up()
  return session
end

local session = start()
local editor = window("editor", 1, 0)
assert(not session.take("canvas", 1, editor), "a canvas was given the areas of zones")
assert(not session.take("zones", 1, editor, function() return false end), "a place turned down was given")
-- The config loads again before anything was written, as it does at each login.
session = start()
assert(session.desk(6).x == 0, "the desk of an earlier session was still moved")
assert(session.take("zones", 1, editor).areas == "1+2", "an app did not get its areas back")
assert(not session.take("zones", 1, editor), "the same areas were given twice")
assert(not session.take("zones", 1, window("gone", 1, 0)), "an app is waited for without end")
assert(read(DIR .. "1"):find("class=mail", 1, true), "the earlier session was not kept")
assert(read(DIR .. "2") == "", "loading the config again counted as another session")

session.trade("6", "4")
assert(session.take("canvas", 4, window("paint", 4, 0)).x == "-40", "a place did not go along with its workspace")

-- Closed as everything is on the way out, it is still there the next time, also
-- when one asks about unsaved work meanwhile.
windows = { window("web", 1, 1), window("term", 3, 0) }
handlers["window.open"]()
run_timers()
assert(start().here()[1].address == "0xterm", "loading the config again lost track of the windows")
session = start()
run_timers()
session.leave()
windows = { window("save changes?", 1, 0) }
handlers["window.open"]()
local release = table.remove(timers, 1)
handlers["window.close"]()
run_timers()
local text = read(FILE)
assert(text:find("class=term.*\nwindow[^\n]*class=web") and text:find("waiting\t[^\n]*class=notes"), "logging out forgot what was open:\n" .. text)
-- Still here a while later, it goes on as before.
release()
assert(not read(FILE):find("class=web", 1, true), "nothing is saved after logging out came to nothing")
LUA
rm -r "$home_dir/.local/state/reynard/sessions"
pass "the next session has the places windows had"

XDG_STATE_HOME="$home_dir/.local/state" lua - <<'LUA' || fail "zones keep every window in one place, within reach"
package.path = os.getenv("ROOT") .. "/?.lua;" .. package.path
local zones = require("default.hypr.zones")

local function check(state, windows, where)
  local taken, seen = {}, 0
  for _, place in ipairs(state.places) do
    for _, area in ipairs(place.areas) do
      assert(not taken[area], where .. ": two places have area " .. area)
      taken[area] = true
    end
    for _, window in ipairs(place.windows) do
      assert(not taken[window], where .. ": " .. window .. " is in two places")
      taken[window] = true
      seen = seen + 1
    end
  end
  assert(seen == windows, where .. ": a window got lost")
end

math.randomseed(7)
for name, set in pairs(zones.SETS) do
  for _, area in ipairs({ { x = 0, y = 30, w = 1600, h = 970 }, { x = 0, y = 0, w = 900, h = 1600 } }) do
    local boxes = zones.boxes(set, area)

    for from in ipairs(boxes) do
      local reached, queue = { [from] = true }, { from }
      while #queue > 0 do
        local index = table.remove(queue)
        for _, direction in ipairs({ "l", "r", "u", "d" }) do
          local to = zones.beside(boxes, index, direction)
          if to and not reached[to] then
            reached[to] = true
            table.insert(queue, to)
          end
        end
      end
      for index in ipairs(boxes) do
        assert(reached[index], name .. ": the arrows never get from " .. from .. " to " .. index)
      end
    end

    -- Windows dropped anywhere, borders between two areas included.
    local state = { boxes = boxes, places = {} }
    local windows = {}
    for number = 1, 7 do
      windows[number] = "w" .. number
      local empty = zones.under(boxes, { x = area.x + math.random() * area.w * 0.999, y = area.y + math.random() * area.h * 0.999 })
      zones.put(state, windows[number], empty)
    end
    for step = 1, 300 do
      local areas = zones.under(boxes, { x = area.x + math.random() * area.w * 0.999, y = area.y + math.random() * area.h * 0.999 })
      zones.put(state, windows[math.random(7)], areas)
      for index = #state.places, 1, -1 do
        if #state.places[index].windows == 0 then
          table.remove(state.places, index)
        end
      end
      check(state, 7, name .. ", drop " .. step)
    end
  end
end

local boxes = zones.boxes(zones.SETS.studio, { x = 0, y = 0, w = 1000, h = 1000 })
assert(#zones.under(boxes, { x = 690, y = 300 }) == 2, "the line between two areas isn't both")
assert(#zones.under(boxes, { x = 300, y = 670 }) == 1, "two areas that don't share a whole line are taken together")
LUA
pass "zones keep every window in one place, within reach"
