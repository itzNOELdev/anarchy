-- Per-monitor workspaces: every monitor has its own workspaces 1-10, the way
-- Niri gives every output its own.
--
-- Hyprland numbers workspaces globally, so each monitor owns a block of ten:
-- the laptop panel 1-10, the next monitor 11-20, and so on. Super + 3 goes to
-- the third workspace in the focused monitor's block, and the bar labels each
-- monitor's workspaces 1-10.
--
-- A monitor borrows its block, and is known by its make, model and serial: a
-- dock renames its connectors between plugs, and Hyprland hands a free id to
-- whichever display turns up next. One that stays plugged in never changes
-- block, and one that returns finds its own if nobody took it over meanwhile. A
-- new one takes the first that no plugged-in monitor has. As a session starts,
-- with nothing open yet, the plugged-in ones get the first blocks, so a lone
-- monitor always has 1-10, however many came before it. What is kept under the
-- numbers, as the layouts, moves along with a monitor whose block changes. The
-- state file has the blocks, and the bar reads it to know which is its own.
--
-- Hyprland already moves an unplugged monitor's workspaces onto another one and
-- returns them when it comes back, as Niri does, but it recognizes the monitor
-- by its connector, and it puts a new monitor on the next free workspace number
-- rather than in its own block. Reconciling on every monitor change keeps each
-- monitor on its own block. Workspaces whose monitor is unplugged join the
-- block of the one they landed on, after its own, as Niri appends them to
-- another output, and a second state file remembers where each came from so it
-- goes back, under its old number, when that monitor returns. A different
-- monitor that is plugged in instead is lent them, out of sight. With no room in the block they stay guests, and the bar
-- lists them after the monitor's own.

-- That is the style "own". "counted" is the same with other labels: 1-10 on the
-- main monitor, 11-20 on the next, from left to right. They are worked out from
-- the monitors that are there, whatever blocks those have, so nothing changes its
-- number in Hyprland for it. With "shared" there is one set of ten, each of them on
-- whichever monitor it was opened on, or on the one it is tied to.
-- reynard-workspace writes both choices.

local paths = require("default.hypr.paths")

local SLOTS = 10
local STATE_DIR = paths.state_home .. "/reynard/monitors"
local STATE_FILE = STATE_DIR .. "/workspaces"
local MERGED_FILE = STATE_DIR .. "/workspaces-merged"
local STYLE_FILE = STATE_DIR .. "/numbering"
local TIED_FILE = STATE_DIR .. "/tied"
local MAIN_FILE = STATE_DIR .. "/main"
-- For the shell: the style, and where the labels of each block begin.
local LABELS_FILE = STATE_DIR .. "/labels"

local M = { slots = SLOTS }

local style = "own"

-- With one set for all: number -> identity of the monitor it always opens on.
local tied = {}

local function load_style()
  local file = io.open(STYLE_FILE, "r")
  local text = file and file:read("l")
  if file then
    file:close()
  end
  style = (text == "counted" or text == "shared") and text or "own"

  tied = {}
  for line in io.lines(TIED_FILE) do
    local number, identity = line:match("^(%d+)\t(.+)$")
    if number then
      tied[tonumber(number)] = identity
    end
  end
end

pcall(load_style)

-- Identity -> block, kept across sessions.
local blocks = {}
local written = nil

-- Connector -> identity for the monitors plugged in now.
local current = {}

-- Identity -> connector of each built-in screen. It can't be swapped for another,
-- so its block waits for it while the lid is closed. In the file, the connector of
-- one that is off has a ~ before it.
local panels = {}

local function internal(monitor)
  return monitor.name:match("^eDP") or monitor.name:match("^LVDS") or monitor.name:match("^DSI")
end

local function load_blocks()
  local file = io.open(STATE_FILE, "r")
  if not file then
    return
  end

  for line in file:lines() do
    local block, connector, identity = line:match("^(%d+)\t([^\t]*)\t(.+)$")
    if block then
      blocks[identity] = tonumber(block)
      if connector:sub(1, 1) == "~" then
        panels[identity] = connector:sub(2)
      elseif connector ~= "" then
        current[connector] = identity
        if internal({ name = connector }) then
          panels[identity] = connector
        end
      end
    end
  end

  file:close()
end

load_blocks()

-- Workspace id -> where it came from, { id, identity, lent }, for each workspace
-- that joined another monitor's block while its own monitor was unplugged. One
-- that is lent is on a monitor that took the place of its own. Kept in a file to outlive config reloads, and cleared when Hyprland starts.
local merged = {}

local function load_merged()
  local file = io.open(MERGED_FILE, "r")
  if not file then
    return
  end

  for line in file:lines() do
    local id, original, lent, identity = line:match("^(%d+)\t(%d+)\t(%d)\t(.+)$")
    if id then
      merged[tonumber(id)] = { id = tonumber(original), identity = identity, lent = lent == "1" }
    end
  end

  file:close()
end

load_merged()

local function save_merged()
  local ids = {}
  for id in pairs(merged) do
    ids[#ids + 1] = id
  end
  table.sort(ids)

  local lines = {}
  for _, id in ipairs(ids) do
    lines[#lines + 1] = id .. "\t" .. merged[id].id .. "\t" .. (merged[id].lent and 1 or 0) .. "\t" .. merged[id].identity .. "\n"
  end

  local file = io.open(MERGED_FILE, "w")
  if not file then
    os.execute("mkdir -p " .. o.shell_quote(STATE_DIR))
    file = io.open(MERGED_FILE, "w")
  end

  if file then
    file:write(table.concat(lines))
    file:close()
  end
end

-- One line per monitor ever seen: its block, its connector while it is plugged
-- in, and its identity. The bar maps its own connector to a block from this.
local function save(monitors, identities)
  local connector = {}
  for _, monitor in ipairs(monitors) do
    connector[identities[monitor.name]] = monitor.name
  end

  local rows = {}
  for identity, block in pairs(blocks) do
    local on = connector[identity] or panels[identity] and "~" .. panels[identity] or ""
    rows[#rows + 1] = { block = block, line = block .. "\t" .. on .. "\t" .. identity }
  end
  table.sort(rows, function(left, right) return left.block < right.block end)

  local lines = {}
  for _, row in ipairs(rows) do
    lines[#lines + 1] = row.line
  end
  local content = table.concat(lines, "\n") .. "\n"

  if content == written then
    return
  end

  local file = io.open(STATE_FILE, "w")
  if not file then
    os.execute("mkdir -p " .. o.shell_quote(STATE_DIR))
    file = io.open(STATE_FILE, "w")
  end

  if file then
    file:write(content)
    file:close()
    written = content
  end
end

-- The monitors that show workspaces of their own. `gone` names one Hyprland
-- still lists while it reports the monitor's removal. FALLBACK is what it stands
-- in with while there is none, as when the only one sleeps.
local function connected(gone)
  local monitors = {}

  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror and monitor.name ~= gone and monitor.name ~= "FALLBACK" then
      monitors[#monitors + 1] = monitor
    end
  end

  -- The laptop panel claims the first block, so a laptop keeps 1-10 on its own
  -- screen whatever is plugged in.
  table.sort(monitors, function(left, right)
    if (internal(left) ~= nil) ~= (internal(right) ~= nil) then
      return internal(left) ~= nil
    end
    return left.id < right.id
  end)

  return monitors
end

-- Make, model and serial. Two monitors that report the same, such as a pair
-- without serials, are told apart by connector order when they first appear,
-- and each keeps that identity while it stays plugged in, so unplugging one of
-- the pair doesn't hand its block to the other.
local function identities_of(monitors)
  local identities = {}
  local taken = {}

  local function described(monitor)
    local description = monitor.description or ""
    return description ~= "" and description or monitor.name
  end

  for _, monitor in ipairs(monitors) do
    local identity = current[monitor.name]
    if identity and not taken[identity] and identity:gsub(" #%d+$", "") == described(monitor) then
      identities[monitor.name] = identity
      taken[identity] = true
    end
  end

  local ordered = {}
  for _, monitor in ipairs(monitors) do
    ordered[#ordered + 1] = monitor
  end
  table.sort(ordered, function(left, right) return left.name < right.name end)

  for _, monitor in ipairs(ordered) do
    if not identities[monitor.name] then
      local identity = described(monitor)
      local count = 1
      while taken[identity] do
        count = count + 1
        identity = described(monitor) .. " #" .. count
      end
      identities[monitor.name] = identity
      taken[identity] = true
    end
  end

  current = identities

  return identities
end

-- Each connected monitor's identity, keyed by connector, for settings that
-- belong to the physical monitor rather than the port (see monitor-settings).
function M.identities()
  return identities_of(connected())
end

local function block_of_id(id)
  return (id - 1) // SLOTS
end

local function slot_of_id(id)
  return (id - 1) % SLOTS + 1
end

local function identity_of_block(block)
  for identity, owned in pairs(blocks) do
    if owned == block then
      return identity
    end
  end

  return nil
end

local function regular(workspace)
  return workspace and not workspace.special and workspace.id > 0
end

local function unclaimed_block()
  local block = 0
  while identity_of_block(block) do
    block = block + 1
  end

  return block
end

-- What is kept under the numbers of two blocks changes places. With one set for all
-- they are nobody's.
local function trade_blocks(left, right)
  if o.workspace_sets_trade and style ~= "shared" then
    o.workspace_sets_trade(left * SLOTS, right * SLOTS, SLOTS)
  end
end

-- The first block that no plugged-in monitor has. One that is away and had it
-- gets another, with its layouts.
local function take_block(here)
  local block = 0
  while true do
    local owned_by = identity_of_block(block)
    if not owned_by then
      return block
    end

    if not here[owned_by] and not panels[owned_by] then
      local spare = unclaimed_block()
      blocks[owned_by] = spare
      trade_blocks(block, spare)
      -- Its workspaces are still there when no monitor was left to take them in.
      for _, workspace in ipairs(style ~= "shared" and hl.get_workspaces() or {}) do
        local id = workspace.id
        if regular(workspace) and block_of_id(id) == block and (workspace.windows or 0) > 0 and not merged[id] then
          merged[id] = { id = id, identity = owned_by, lent = true }
          if o.workspace_trades then
            o.workspace_trades(spare * SLOTS + slot_of_id(id), id)()
          end
        end
      end
      save_merged()
      return block
    end

    block = block + 1
  end
end

-- Each connected monitor's block, giving one to a monitor that has none. Keyed by
-- connector.
local function assign(monitors)
  local identities = identities_of(monitors)
  local by_connector = {}
  local here = {}

  for _, monitor in ipairs(monitors) do
    local identity = identities[monitor.name]
    here[identity] = true
    if internal(monitor) then
      panels[identity] = monitor.name
    end
  end

  for _, monitor in ipairs(monitors) do
    local identity = identities[monitor.name]
    if not blocks[identity] then
      blocks[identity] = take_block(here)
    end
    by_connector[monitor.name] = blocks[identity]
  end

  save(monitors, identities)

  return by_connector, identities
end

-- With nothing open yet, the monitors that are there get the first blocks: the
-- built-in screen, and then the others in the order they had.
local function close_ranks()
  local monitors = connected()
  local _, identities = assign(monitors)

  local order = {}
  for _, monitor in ipairs(monitors) do
    order[#order + 1] = { identity = identities[monitor.name], internal = internal(monitor) ~= nil }
  end
  table.sort(order, function(left, right)
    if left.internal ~= right.internal then
      return left.internal
    end
    return blocks[left.identity] < blocks[right.identity]
  end)

  for index, entry in ipairs(order) do
    local wanted, had = index - 1, blocks[entry.identity]
    if had ~= wanted then
      local other = identity_of_block(wanted)
      blocks[entry.identity] = wanted
      if other then
        blocks[other] = had
      end
      trade_blocks(wanted, had)
    end
  end

  return #monitors > 0
end

-- Give a workspace another id, carrying where it came from with it.
local function renumber(workspace, id)
  local old = workspace.id
  -- Its layout, and where everything is in it, are kept under its number.
  local settle_in = o.workspace_trades and o.workspace_trades(old, id)
  hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(old), id = id }))
  if settle_in then
    settle_in()
  end

  -- A record left under the new id belonged to a workspace that has gone.
  if merged[old] or merged[id] then
    merged[id] = merged[old]
    merged[old] = nil
    save_merged()
  end
end

local function owner(id, monitors, by_connector)
  if id < 1 then
    return nil
  end

  for _, monitor in ipairs(monitors) do
    if by_connector[monitor.name] == block_of_id(id) then
      return monitor
    end
  end

  return nil
end

local function name_of(identity)
  for connector, known in pairs(current) do
    if known == identity and hl.get_monitor(connector) then
      return connector
    end
  end

  return nil
end

-- Which block's labels come first: the main monitor's, and then from left to right.
local function in_order()
  local file = io.open(MAIN_FILE, "r")
  local main = file and file:read("l")
  if file then
    file:close()
  end

  local monitors = connected()
  local by_connector, identities = assign(monitors)
  local first = nil
  for _, monitor in ipairs(monitors) do
    if identities[monitor.name] == main then
      first = monitor.name
    end
  end
  first = first or monitors[1] and monitors[1].name

  table.sort(monitors, function(left, right)
    if (left.name == first) ~= (right.name == first) then
      return left.name == first
    end
    local x, y = (left.x or 0) - (right.x or 0), (left.y or 0) - (right.y or 0)
    if x ~= 0 or y ~= 0 then
      return x < 0 or x == 0 and y < 0
    end
    return left.id < right.id
  end)

  local order = {}
  for index, monitor in ipairs(monitors) do
    order[index] = { connector = monitor.name, block = by_connector[monitor.name] }
  end
  return order
end

local told = nil

local function save_labels()
  local lines = { style }
  for index, entry in ipairs(style == "counted" and in_order() or {}) do
    lines[#lines + 1] = entry.block .. "\t" .. (index - 1) * SLOTS
  end
  for number, identity in pairs(style == "shared" and tied or {}) do
    lines[#lines + 1] = "tied\t" .. number .. "\t" .. (name_of(identity) or "")
  end
  local text = table.concat(lines, "\n") .. "\n"
  if text == told then
    return
  end
  local file = io.open(LABELS_FILE, "w")
  if file then
    file:write(text)
    file:close()
    told = text
  end
end

-- The number a workspace goes by.
function M.label(id)
  if style == "shared" then
    return id
  end
  for index, entry in ipairs(style == "counted" and in_order() or {}) do
    if entry.block == block_of_id(id) then
      return (index - 1) * SLOTS + slot_of_id(id)
    end
  end
  return slot_of_id(id)
end

-- Whether a workspace that isn't there yet would open on a monitor.
function M.may_open(id, monitor)
  if style ~= "shared" then
    return true
  end
  local home = tied[id] and name_of(tied[id])
  return not hl.get_workspace(id) and (not home or home == monitor.name)
end

-- The workspace id of a slot on a monitor.
function M.workspace_id(monitor, slot)
  if style == "shared" then
    return slot
  end
  local by_connector = assign(connected())
  return (by_connector[monitor.name] or 0) * SLOTS + slot
end

-- The workspace a monitor falls back to when what it shows isn't its own: the
-- lowest of its own already on it, or its first.
local function home(monitor, block)
  local best = nil

  for _, workspace in ipairs(hl.get_workspaces()) do
    if regular(workspace) and block_of_id(workspace.id) == block and workspace.monitor
      and workspace.monitor.name == monitor.name and (not best or workspace.id < best) then
      best = workspace.id
    end
  end

  return best or block * SLOTS + 1
end

-- Show a workspace on a monitor, bringing it over from another or creating it
-- there. Bringing it over is a move rather than a focus on the current monitor,
-- which swaps the two monitors' workspaces when it is visible over there.
local function show(monitor, id)
  local workspace = hl.get_workspace(id)

  if workspace and workspace.monitor and workspace.monitor.name ~= monitor.name then
    hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
    workspace = hl.get_workspace(id)
  end

  if workspace then
    monitor:set_workspace(workspace)
  else
    hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  end
end

-- Moving a monitor's visible workspace away leaves Hyprland to fill the gap
-- with any workspace it finds, or a fresh one with the lowest free number, so
-- put the monitor back on one of its own.
local function settle(monitor, monitors, by_connector)
  local block = by_connector[monitor.name]
  local active = monitor.active_workspace

  if block and regular(active) and block_of_id(active.id) ~= block and owner(active.id, monitors, by_connector) then
    show(monitor, home(monitor, block))
  end
end

-- Bring a workspace of this monitor's block back from wherever an unplug left
-- it. Moving it explicitly, rather than focusing it on the current monitor,
-- keeps Hyprland from swapping the two monitors' workspaces when it is visible
-- over there.
local function reclaim(monitor, id)
  local workspace = hl.get_workspace(id)
  if not workspace or (workspace.monitor and workspace.monitor.name == monitor.name) then
    return
  end

  local away = workspace.monitor
  hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))

  if away then
    local monitors = connected()
    settle(away, monitors, assign(monitors))
  end
end

-- Renumber a workspace into a block, keeping its slot when that one is free and
-- taking the first free one otherwise. False when all ten are taken.
local function adopt(workspace, block)
  local wanted = block * SLOTS + slot_of_id(workspace.id)
  local candidates = { wanted }
  for slot = 1, SLOTS do
    candidates[#candidates + 1] = block * SLOTS + slot
  end

  for _, id in ipairs(candidates) do
    if not hl.get_workspace(id) then
      renumber(workspace, id)
      return true
    end
  end

  return false
end

-- The first free id after the highest of a block in use, as Niri appends an
-- unplugged output's workspaces after another's, or any free one in the block
-- when the last is taken. `promised` has numbers that are about to be. Nil when all
-- ten are.
local function append_slot(block, promised)
  promised = promised or {}
  local highest = block * SLOTS
  for id in pairs(promised) do
    if block_of_id(id) == block and id > highest then
      highest = id
    end
  end
  for _, workspace in ipairs(hl.get_workspaces()) do
    if regular(workspace) and block_of_id(workspace.id) == block and workspace.id > highest then
      highest = workspace.id
    end
  end

  if highest < block * SLOTS + SLOTS then
    return highest + 1
  end

  for id = block * SLOTS + 1, block * SLOTS + SLOTS do
    if not hl.get_workspace(id) and not promised[id] then
      return id
    end
  end

  return nil
end

local show_shared, share

local function target_monitor(name)
  if name then
    return hl.get_monitor(name)
  end

  return hl.get_active_monitor()
end

-- Bind actions return functions for hl.dispatch, so `hyprctl dispatch
-- 'o.workspaces.focus(3)'` runs the same thing as the key. The keybindings menu
-- replays a bind through that expression.
local function action(fn, expression)
  o.bind_expressions[fn] = expression
  return fn
end

local function literal(value)
  if value == nil then
    return "nil"
  end
  return string.format("%q", value)
end

-- The monitor one of a set for all opens on: the one it is tied to, or the named or
-- focused one.
local function place_for(number, monitor_name)
  local home = tied[number] and name_of(tied[number])
  return home and hl.get_monitor(home) or target_monitor(monitor_name)
end

-- Go to one of a set for all, wherever it is.
function show_shared(number, monitor_name)
  local monitor = not hl.get_workspace(number) and place_for(number, monitor_name)
  if monitor and not monitor.focused then
    hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
  end
  hl.dispatch(hl.dsp.focus({ workspace = tostring(number) }))
end

-- Go to a workspace by the number it is seen under.
function M.go(number)
  local slot = (number - 1) % SLOTS + 1
  if style ~= "counted" then
    return number <= SLOTS and M.focus(slot)() or nil
  end
  local entry = in_order()[block_of_id(number) + 1]
  if entry then
    M.focus(slot, entry.connector)()
  end
end

-- Go to a slot on a monitor, the focused one unless named.
function M.focus(slot, monitor_name)
  return action(function()
    if style == "shared" then
      return show_shared(slot, monitor_name)
    end

    local monitor = target_monitor(monitor_name)
    if not monitor then
      return
    end

    if not monitor.focused then
      hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
    end

    local id = M.workspace_id(monitor, slot)
    reclaim(monitor, id)
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  end, "o.workspaces.focus(" .. slot .. (monitor_name and ", " .. literal(monitor_name) or "") .. ")")
end

-- Move the active window to a slot on the focused monitor, following it unless
-- `follow` is false.
function M.move_window(slot, follow)
  return action(function()
    local window = hl.get_active_window()
    local monitor = hl.get_active_monitor()
    if not window or not monitor then
      return
    end

    local id = M.workspace_id(monitor, slot)
    if style ~= "shared" then
      reclaim(monitor, id)
    elseif not hl.get_workspace(id) then
      -- It opens on the monitor in use, so it is taken to its own once it is there.
      local home = place_for(id)
      if home and home.name ~= monitor.name then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false, window = "address:" .. window.address }))
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = home.name }))
        if follow ~= false then
          hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
        end
        return
      end
    end
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = follow ~= false, window = "address:" .. window.address }))
  end, "o.workspaces.move_window(" .. slot .. (follow == false and ", false" or "") .. ")")
end

-- Move the active workspace to the monitor in a direction, where it joins that
-- monitor's block, under the same number when it is free. With all ten taken it
-- keeps its number and stays a guest until its own monitor wants it back.
function M.move_to_monitor(direction)
  return action(function()
    local workspace = hl.get_active_workspace()
    if not regular(workspace) then
      return
    end

    -- Hyprland reports a move toward no monitor as an error on screen.
    local target = hl.get_monitor(direction)
    if not target then
      return
    end

    local id = workspace.id
    local from = hl.get_active_monitor()
    hl.dispatch(hl.dsp.workspace.move({ monitor = target.name }))

    local moved = hl.get_workspace(id)
    if not moved or not moved.monitor or (from and moved.monitor.name == from.name) then
      return
    end

    -- Moved by hand, it belongs where it was put, as in Niri.
    if merged[id] then
      merged[id] = nil
      save_merged()
    end

    if style == "shared" then
      hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
      return
    end

    local monitors = connected()
    local by_connector = assign(monitors)
    local block = by_connector[moved.monitor.name]
    if block and block_of_id(id) ~= block then
      adopt(moved, block)
    end
    if from then
      settle(from, monitors, by_connector)
    end

    -- Settling the monitor it left can take focus; it belongs with the
    -- workspace that moved.
    hl.dispatch(hl.dsp.focus({ workspace = tostring(moved.id) }))
  end, "o.workspaces.move_to_monitor(" .. literal(direction) .. ")")
end

-- Move the focused window onto the workspace the monitor in that direction
-- shows, and follow it there.
function M.move_window_to_monitor(direction)
  return action(function()
    local target = hl.get_monitor(direction)
    if target then
      hl.dispatch(hl.dsp.window.move({ monitor = target.name }))
    end
  end, "o.workspaces.move_window_to_monitor(" .. literal(direction) .. ")")
end

-- Where each workspace of a set for all is, by what the monitor is. Hyprland has moved
-- them by the time it tells that a monitor is gone, so this is only brought up to date
-- while nothing is being moved away.
local lives = {}
local leaving = false

local function remember()
  if leaving or style ~= "shared" then
    return
  end
  local identities = identities_of(connected())
  lives = {}
  for _, workspace in ipairs(hl.get_workspaces()) do
    local on = regular(workspace) and workspace.monitor
    lives[workspace.id] = on and identities[on.name] or nil
  end
end

-- The same as below with one set for all monitors. A workspace keeps its number
-- wherever it is. Those of a monitor that is unplugged go back to it as it returns,
-- and one that is tied to a monitor goes there when that arrives.
function share(monitors, added)
  local _, identities = assign(monitors)
  local here = {}
  for _, monitor in ipairs(monitors) do
    here[identities[monitor.name]] = monitor.name
  end
  local focused_window, focused_monitor = hl.get_active_window(), hl.get_active_monitor()
  local changed = false

  local function others()
    local list = {}
    for _, workspace in ipairs(hl.get_workspaces()) do
      if regular(workspace) then
        list[#list + 1] = workspace
      end
    end
    table.sort(list, function(left, right) return left.id < right.id end)
    return list
  end

  -- The first number nobody has that may open here.
  local function unused(identity)
    for number = 1, SLOTS do
      if not hl.get_workspace(number) and (not tied[number] or not here[tied[number]] or tied[number] == identity) then
        return number
      end
    end
    return nil
  end

  for _, workspace in ipairs(others()) do
    local id = workspace.id
    if (workspace.windows or 0) > 0 then
      local on = workspace.monitor and workspace.monitor.name
      local lived = lives[id]
      if lived and not here[lived] and not merged[id] then
        merged[id] = { id = id, identity = lived }
      end
      local origin = merged[id]
      local to = origin and here[origin.identity] or added and tied[id] and here[tied[id]]
      if origin and here[origin.identity] then
        merged[id] = nil
      end
      -- Hyprland gives a connector what it ever had, wherever that was since.
      if not to and added and on == added and here[lived] and here[lived] ~= added then
        to = here[lived]
      end
      if not to and not (on and identities[on]) then
        to = added and identities[added] and added or monitors[1].name
      end
      if to and to ~= on then
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = to }))
        changed = true
      end
      -- From before there was one set for all, or from a window rule.
      if id > SLOTS then
        local number = not hl.get_workspace(slot_of_id(id)) and slot_of_id(id) or unused(identities[workspace.monitor.name])
        if number then
          renumber(workspace, number)
          changed = true
        end
      end
    end
  end
  save_merged()

  -- A monitor that arrives shows what it has, and any other a number there is a key
  -- for, as long as there are any.
  for _, monitor in ipairs(monitors) do
    local identity, active = identities[monitor.name], monitor.active_workspace
    local empty = not regular(active) or (active.windows or 0) == 0
    local wrong = empty and (not regular(active) or active.id > SLOTS or tied[active.id] and tied[active.id] ~= identity and here[tied[active.id]])
    if empty and (monitor.name == added or wrong) then
      local id = nil
      for _, workspace in ipairs(others()) do
        if (workspace.windows or 0) > 0 and workspace.monitor and workspace.monitor.name == monitor.name then
          id = id or workspace.id
        end
      end
      for number = 1, id and 0 or SLOTS do
        if tied[number] == identity and not hl.get_workspace(number) then
          id = id or number
        end
      end
      id = id or wrong and unused(identity)
      if id then
        show(monitor, id)
        changed = true
      end
    end
  end

  if changed then
    if focused_window and hl.get_window("address:" .. focused_window.address) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. focused_window.address }))
    elseif focused_monitor and here[identities[focused_monitor.name]] then
      hl.dispatch(hl.dsp.focus({ monitor = focused_monitor.name }))
    end
  end
  leaving = false
  remember()
end

-- Put every workspace whose monitor is plugged in back on it, and every monitor
-- on a workspace of its own. `added` names a monitor that just arrived, which
-- leaves whatever Hyprland put it on; `gone` one being removed.
function M.reconcile(added, gone)
  local monitors = connected(gone)
  if #monitors == 0 then
    return
  end

  if style == "shared" then
    share(monitors, added)
    save_labels()
    return
  end

  local by_connector, identities = assign(monitors)
  local focused_window = hl.get_active_window()
  local focused_monitor = hl.get_active_monitor()
  local focused_name = focused_monitor and focused_monitor.name
  local changed = false
  -- Whether the monitor that just arrived is lent workspaces of another.
  local borrows = false

  -- The first of a monitor's own with nothing on it.
  local function bare(block)
    for id = block * SLOTS + 1, block * SLOTS + SLOTS do
      local workspace = hl.get_workspace(id)
      if not workspace or (workspace.windows or 0) == 0 then
        return id
      end
    end
    return nil
  end

  local function own_views()
    for _, monitor in ipairs(monitors) do
      local block = by_connector[monitor.name]

      -- What it is lent may not be for whoever looks at it, as on a projector.
      local empty = borrows and monitor.name == added and bare(block)
      if empty then
        borrows = false
        show(monitor, empty)
        changed = true
      end

      local active = monitor.active_workspace
      local own = regular(active) and block_of_id(active.id) == block

      -- A workspace whose monitor is unplugged stays in view where it was put,
      -- unless this monitor has only just arrived on it. An empty one is only
      -- the number Hyprland starts a monitor on.
      local guest = regular(active) and not owner(active.id, monitors, by_connector) and monitor.name ~= added
        and (active.windows or 0) > 0

      if not own and not guest then
        show(monitor, home(monitor, block))
        changed = true
      end
    end
  end

  -- A workspace sitting on a monitor other than the plugged-in one that owns it
  -- goes home when a monitor arrives, since that is a monitor returning to the
  -- workspaces an unplug left elsewhere. Otherwise it is one that got there some
  -- other way, such as a session from before workspaces were per monitor or a
  -- window rule naming a number, and it joins the block of the monitor it is
  -- on, so its windows don't jump screens. An empty one is only the number
  -- Hyprland parked a monitor on, and goes away once the monitor shows its own.
  local function place()
    for _, workspace in ipairs(hl.get_workspaces()) do
      if regular(workspace) and workspace.monitor and (workspace.windows or 0) > 0 then
        local home_monitor = owner(workspace.id, monitors, by_connector)
        if home_monitor and home_monitor.name ~= workspace.monitor.name then
          local here = by_connector[workspace.monitor.name]
          if added or not here or not adopt(workspace, here) then
            hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(workspace.id), monitor = home_monitor.name }))
          end
          changed = true
        end
      end
    end
  end

  local function at_hand(identity)
    for _, monitor in ipairs(monitors) do
      if identities[monitor.name] == identity then
        return monitor
      end
    end

    return nil
  end

  local function remembered()
    local ids = {}
    for id in pairs(merged) do
      ids[#ids + 1] = id
    end
    table.sort(ids)
    return ids
  end

  local function in_view(workspace)
    local on = regular(workspace) and workspace.monitor
    return on and by_connector[on.name] and on.active_workspace and on.active_workspace.id == workspace.id
  end

  -- Onto a monitor, under the number it had where it came from when that is free.
  -- Answers the number it has then.
  local function bring(workspace, origin, monitor)
    local block = by_connector[monitor.name]
    local wanted = block * SLOTS + slot_of_id(origin.id)
    if not workspace.monitor or workspace.monitor.name ~= monitor.name then
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(workspace.id), monitor = monitor.name }))
    end

    -- Hyprland can park a returning monitor on the very number that is
    -- coming home. Move that empty placeholder aside before restoring it.
    local parked = hl.get_workspace(wanted)
    if workspace.id ~= wanted and parked and parked.windows == 0 and not merged[wanted]
      and parked.monitor and parked.monitor.name == monitor.name and monitor.name == added then
      for slot = SLOTS, 1, -1 do
        local spare = block * SLOTS + slot
        if not hl.get_workspace(spare) and not merged[spare] then
          hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(wanted), id = spare }))
          monitor:set_workspace(workspace)
          break
        end
      end
    end
    if workspace.id ~= wanted and not hl.get_workspace(wanted) then
      renumber(workspace, wanted)
      changed = true
      return wanted
    end

    if block_of_id(workspace.id) ~= block then
      adopt(workspace, block)
    end
    changed = true
    return workspace.id
  end

  -- Workspaces that joined another monitor's block while theirs was unplugged
  -- go back to it, under their old numbers when those are free.
  -- One that was lent and is being looked at stays, as if it had been moved there.
  local function restore()
    for _, id in ipairs(remembered()) do
      local origin = merged[id]
      local workspace = hl.get_workspace(id)
      local monitor = at_hand(origin.identity)
      if monitor then
        merged[id] = nil
        save_merged()

        -- Hyprland may have put it on the monitor that returns already.
        local there = regular(workspace) and workspace.monitor and workspace.monitor.name == monitor.name
        if regular(workspace) and (there or not (origin.lent and in_view(workspace))) then
          bring(workspace, origin, monitor)
        end
      end
    end
  end

  -- A monitor that arrives with nothing of its own to come back is there in place
  -- of one that is away, and is lent what waits for that one. What someone is
  -- looking at stays where it is.
  local function lend()
    local monitor = added and by_connector[added] and hl.get_monitor(added)
    if not monitor or internal(monitor) then
      return
    end

    for _, workspace in ipairs(hl.get_workspaces()) do
      if regular(workspace) and (workspace.windows or 0) > 0 and not merged[workspace.id] and block_of_id(workspace.id) == by_connector[added] then
        return
      end
    end

    local of = nil
    for _, id in ipairs(remembered()) do
      local origin = merged[id]
      if not origin.lent and not panels[origin.identity] and not at_hand(origin.identity) and regular(hl.get_workspace(id)) and (not of or origin.id < of.id) then
        of = origin
      end
    end

    for _, id in ipairs(of and remembered() or {}) do
      local origin = merged[id]
      local workspace = hl.get_workspace(id)
      if not origin.lent and origin.identity == of.identity and regular(workspace) and not in_view(workspace) then
        local now = bring(workspace, origin, monitor)
        merged[id] = nil
        merged[now] = { id = origin.id, identity = origin.identity, lent = true }
        save_merged()
        borrows = #monitors > 1
      end
    end
  end

  -- A workspace whose monitor is unplugged joins the block of the monitor it
  -- waits on, after that monitor's own, and remembers where it came from. One
  -- that no monitor ever had, as from a window rule, just joins. An empty one is
  -- left to go away, and one with no room stays a guest.
  local function merge()
    local guests = {}
    for _, workspace in ipairs(hl.get_workspaces()) do
      local on = regular(workspace) and workspace.monitor
      if regular(workspace) and (workspace.windows or 0) > 0 and not (on and on.name == gone) and not owner(workspace.id, monitors, by_connector) then
        guests[#guests + 1] = workspace
      end
    end
    table.sort(guests, function(left, right) return left.id < right.id end)

    for _, workspace in ipairs(guests) do
      local old = workspace.id
      local on = workspace.monitor and by_connector[workspace.monitor.name] and workspace.monitor.name
      if not on then
        -- Left on none, as when every monitor was gone for a while.
        on = added and by_connector[added] and added or by_connector[focused_name] and focused_name or monitors[1].name
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(old), monitor = on }))
        changed = true
      end

      local identity = identity_of_block(block_of_id(old))
      if not merged[old] and not identity then
        changed = adopt(workspace, by_connector[on]) or changed
      else
        -- One merged before keeps the monitor it first came from.
        merged[old] = merged[old] or { id = old, identity = identity }
        merged[old].lent = false
        local id = append_slot(by_connector[on])
        if id then
          renumber(workspace, id)
          changed = true
        end
        save_merged()
      end
    end
  end

  restore()
  lend()

  -- Views first for a new monitor, so the number Hyprland gave it is left empty
  -- and goes away instead of being carried to the monitor that owns it.
  if added then
    own_views()
  end
  place()
  merge()

  -- Moving a visible workspace home leaves a gap Hyprland fills with anything.
  own_views()

  if changed then
    if focused_window and hl.get_window("address:" .. focused_window.address) then
      hl.dispatch(hl.dsp.focus({ window = "address:" .. focused_window.address }))
    elseif focused_name and focused_name ~= gone and hl.get_monitor(focused_name) then
      hl.dispatch(hl.dsp.focus({ monitor = focused_name }))
    end
  end
  save_labels()
end

-- From reynard-workspace, which wrote down what was chosen.
function M.choose()
  local was = style
  pcall(load_style)
  lives = was == "shared" and lives or {}
  if was == "shared" and style ~= "shared" then
    -- Its number said nothing of the monitor it is on.
    local by_connector = assign(connected())
    for _, workspace in ipairs(hl.get_workspaces()) do
      local block = regular(workspace) and workspace.monitor and by_connector[workspace.monitor.name]
      if block and (workspace.windows or 0) > 0 and block_of_id(workspace.id) ~= block then
        adopt(workspace, block)
      end
    end
  end
  -- What is open goes to its new number.
  M.reconcile()
  -- And one that is tied to a monitor from now on to that.
  if style == "shared" then
    for number, identity in pairs(tied) do
      local workspace, home = hl.get_workspace(number), name_of(identity)
      if workspace and home and workspace.monitor and workspace.monitor.name ~= home then
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(number), monitor = home }))
      end
    end
    M.reconcile()
  end
end

-- Each workspace that is where another monitor's are, for the session to keep.
function M.visitors()
  local visitors = {}
  for id, origin in pairs(merged) do
    visitors[#visitors + 1] = { workspace = id, display = origin.identity, slot = slot_of_id(origin.id), lent = origin.lent }
  end
  table.sort(visitors, function(left, right) return left.workspace < right.workspace end)
  return visitors
end

-- Numbers that windows of a saved session are on their way to, which start out as
-- visitors rather than as new workspaces.
local awaited = {}

-- A saved session has the numbers and connectors of its time. Gives its lines
-- (session.lua) those the same monitors have now. What was on one that is away
-- comes as if that had been unplugged, and goes back to it as it returns.
function M.translate(lines)
  local monitors = connected()
  if #monitors == 0 then
    return
  end

  local by_connector, identities = assign(monitors)
  local shared = style == "shared"
  local here, names, visits = {}, {}, {}
  for _, monitor in ipairs(monitors) do
    here[identities[monitor.name]] = monitor.name
  end
  local host = monitors[1].name
  for _, line in ipairs(lines.monitor or {}) do
    if line.display then
      names[line.name] = line.display
      if line.focused and here[line.display] then
        host = here[line.display]
      end
    end
  end
  for _, visit in ipairs(lines.visit or {}) do
    visits[visit.workspace] = visit
  end

  local places, promised = {}, {}

  -- Of one set for all: the number it had, or the first nobody has.
  local function free_number(slot)
    for index = 0, SLOTS do
      local number = index == 0 and slot or index
      if not promised[number] and (number == slot or not hl.get_workspace(number)) then
        return number
      end
    end
    local number = SLOTS + 1
    while promised[number] or hl.get_workspace(number) do
      number = number + 1
    end
    return number
  end

  local function settle_on(old, connector, id, origin)
    places[old] = { id = id, monitor = connector }
    promised[id] = true
    if origin then
      merged[id] = origin
      awaited[id] = true
      save_merged()
      if o.workspace_trades and origin.id ~= id and not shared then
        o.workspace_trades(origin.id, id)()
      end
    end
  end

  local function own(old, connector, slot)
    if shared then
      return settle_on(old, connector, free_number(slot))
    end
    local id = by_connector[connector] * SLOTS + slot
    if promised[id] then
      id = append_slot(by_connector[connector], promised) or id
    end
    settle_on(old, connector, id)
  end

  -- Under the number it has among its own monitor's.
  local function visiting(old, connector, display, slot, lent)
    if shared then
      local number = free_number(slot)
      return settle_on(old, connector, number, { id = number, identity = display })
    end
    if not blocks[display] then
      blocks[display] = unclaimed_block()
      save(monitors, identities)
    end
    local origin = { id = blocks[display] * SLOTS + slot, identity = display, lent = lent }
    settle_on(old, connector, append_slot(by_connector[connector], promised) or origin.id, origin)
  end

  -- In the order of their numbers, those with a monitor to be on first.
  local waiting, met = {}, {}
  for _, window in ipairs(lines.window or {}) do
    local old = window.workspace or ""
    local display = names[window.monitor or ""]
    if old:match("^%d+$") and display and not met[old] then
      met[old] = true
      waiting[#waiting + 1] = { old = old, id = tonumber(old), display = display, visit = visits[old] }
    end
  end
  table.sort(waiting, function(left, right) return left.id < right.id end)

  local late = {}
  for _, entry in ipairs(waiting) do
    local visit = entry.visit
    local goes_home = visit and here[visit.display]
    if goes_home then
      own(entry.old, here[visit.display], shared and slot_of_id(entry.id) or tonumber(visit.slot) or 1)
    elseif here[entry.display] and not visit then
      own(entry.old, here[entry.display], slot_of_id(entry.id))
    else
      late[#late + 1] = entry
    end
  end
  for _, entry in ipairs(late) do
    local visit = entry.visit or { display = entry.display, slot = slot_of_id(entry.id) }
    local at = here[entry.display]
    visiting(entry.old, at or host, visit.display, shared and slot_of_id(entry.id) or tonumber(visit.slot) or 1, at ~= nil and visit.lent ~= nil)
  end

  for _, window in ipairs(lines.window or {}) do
    local place = places[window.workspace or ""]
    local display = names[window.monitor or ""]
    -- How large its monitor was goes by the name that had.
    window.measured = window.monitor
    if place then
      window.workspace, window.monitor = tostring(place.id), place.monitor
    elseif display then
      window.monitor = here[display]
    end
  end
  for _, desk in ipairs(lines.desk or {}) do
    local place = places[desk.workspace or ""]
    desk.workspace = place and tostring(place.id) or desk.workspace
  end
  for _, line in ipairs(lines.monitor or {}) do
    local display = names[line.name]
    local place = places[line.workspace or ""]
    line.measured = line.name
    if display then
      line.name = here[display]
      if not place and line.workspace and line.workspace:match("^%d+$") then
        -- It showed one with nothing on it.
        local slot = slot_of_id(tonumber(line.workspace))
        line.workspace = line.name and tostring(shared and slot or by_connector[line.name] * SLOTS + slot) or nil
      end
    end
    if place then
      line.workspace = tostring(place.id)
      -- Another monitor shows it now.
      line.name = line.name == place.monitor and line.name or nil
    end
  end
end

-- What was still awaited isn't coming any more.
function M.arrived()
  for id in pairs(awaited) do
    local workspace = hl.get_workspace(id)
    if not workspace or (workspace.windows or 0) == 0 then
      merged[id] = nil
    end
  end
  awaited = {}
  save_merged()
end

-- Whether the monitors there as the session started have the first blocks. They
-- may all be slower than Hyprland.
local ranked = true

hl.on("hyprland.start", function()
  -- Windows don't outlive a session, so neither do the workspaces that held them,
  -- and what is kept under their numbers goes back.
  for id, origin in pairs(merged) do
    if o.workspace_trades and id ~= origin.id then
      o.workspace_trades(id, origin.id)()
    end
  end
  merged = {}
  save_merged()
  ranked = close_ranks()
  M.reconcile()
end)

-- A workspace created under a remembered number is a new one; the one that
-- came from elsewhere has gone.
hl.on("workspace.created", function(workspace)
  if workspace and awaited[workspace.id] then
    awaited[workspace.id] = nil
  elseif workspace and merged[workspace.id] then
    merged[workspace.id] = nil
    save_merged()
  end
end)

-- Whether no monitor that is plugged in has this number.
local function astray(id)
  if style == "shared" then
    return id > SLOTS
  end
  for _, monitor in ipairs(connected()) do
    if blocks[current[monitor.name]] == block_of_id(id) then
      return false
    end
  end
  return true
end

local function reconcile_soon()
  hl.timer(function()
    M.reconcile()
  end, { type = "oneshot", timeout = 1 })
end

-- A window rule can name a number that is no monitor's. Its workspace joins those
-- of the monitor it is on, or no key would reach it.
local function opened(window)
  local workspace = window and window.workspace
  if regular(workspace) and not merged[workspace.id] and astray(workspace.id) then
    reconcile_soon()
  end
end

hl.on("window.open", opened)
hl.on("window.move_to_workspace", opened)

for _, event in ipairs({ "workspace.created", "workspace.move_to_monitor" }) do
  hl.on(event, function()
    if style == "shared" then
      -- After a monitor that is going has gone.
      hl.timer(remember, { type = "oneshot", timeout = 1 })
    end
  end)
end

hl.on("monitor.layout_changed", save_labels)

-- One that goes away leaves room for a guest that found none.
hl.on("workspace.removed", function()
  for _, workspace in ipairs(style == "shared" and hl.get_workspaces() or {}) do
    if regular(workspace) and workspace.id > SLOTS then
      return reconcile_soon()
    end
  end
  for id in pairs(merged) do
    if astray(id) then
      reconcile_soon()
      return
    end
  end
end)

hl.on("config.reloaded", function()
  M.reconcile()
end)

hl.on("monitor.added", function(monitor)
  ranked = ranked or close_ranks()
  M.reconcile(monitor and monitor.name)
end)

-- Hyprland reports the removal from inside the monitor's teardown, where moving
-- workspaces or focus onto a monitor that was mirroring it crashes Hyprland, so
-- reconcile once the teardown has returned.
hl.on("monitor.removed", function(monitor)
  local name = monitor and monitor.name
  leaving = true
  hl.timer(function()
    M.reconcile(nil, name)
  end, { type = "oneshot", timeout = 1 })
end)

o.workspaces = M

return M
