-- Super + D: every workspace of the monitor at once, each with its layout and its
-- windows where they are. Hyprland keeps which there are and which one is chosen,
-- and the shell draws them (shell/plugins/overview/), told what through
-- Hyprland's event socket. The keys are in bindings/views.lua.
local M = {}

local workspace_modes = require("default.hypr.workspace-modes")
local views = require("default.hypr.views")
local camera = require("default.hypr.camera")
local tabs = require("default.hypr.tabs")

local SUBMAP = "reynard-overview"
local SLOTS = 10
-- Hyprland cuts an event off at 1024 bytes.
local EVENT_UP_TO = 900
-- Windows come and go in bursts, and settle a moment after.
local SETTLE = 60

local session
local defined = false
local rest
local turn = 0
-- How the shell has arranged them, which it says once it knows.
local columns, per_page = 2, 4

-- Of a page, how far one gives past the first and the last.
local GIVE = .12
-- How fast fingers let go for it to be a flick, in pixels a millisecond, and
-- how long they may have rested before that.
local FLICK, RESTED = .3, 80

local function tell(...)
  hl.dispatch(hl.dsp.event(table.concat({ "reynard-overview", ... }, ",")))
end

local function has_tag(window, wanted)
  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == wanted then
      return true
    end
  end
  return false
end

-- The one an arrow goes to. Off the side of a page is the same row of the next.
function M.beside(index, count, direction, columns, per_page)
  local page, spot = (index - 1) // per_page, (index - 1) % per_page
  local row, column = spot // columns, spot % columns
  local function at(page, row, column)
    return page * per_page + row * columns + column + 1
  end
  local to
  if direction == "l" then
    to = column > 0 and at(page, row, column - 1) or page > 0 and at(page - 1, row, columns - 1)
  elseif direction == "r" then
    if column < columns - 1 then
      to = math.min(index + 1, count)
    elseif (page + 1) * per_page < count then
      to = math.min(at(page + 1, row, 0), count)
    end
  elseif direction == "u" then
    to = row > 0 and at(page, row - 1, column)
  elseif (row + 1) * columns < math.min(per_page, count - page * per_page) then
    to = math.min(at(page, row + 1, column), count)
  end
  return to or index
end

-- The part of the monitor windows have to themselves. The bar and the dock stay
-- in sight beside it, over a window that fills the screen too.
local function area_of(monitor)
  local width, height = math.floor(monitor.width / monitor.scale + .5), math.floor(monitor.height / monitor.scale + .5)
  if (monitor.transform or 0) % 2 == 1 then
    width, height = height, width
  end
  local reserved = monitor.reserved or {}
  -- Hyprland's own banner of config errors takes a fraction of a pixel.
  local function taken(side)
    return math.ceil(reserved[side] or 0)
  end
  return { x = taken("left"), y = taken("top"), w = width - taken("left") - taken("right"), h = height - taken("top") - taken("bottom") }
end

-- The workspaces of a monitor in order, and one more to start. Those visiting
-- from a monitor that is gone come after its own, as in the bar.
local function listed(monitor)
  local first = o.workspaces.workspace_id(monitor, 1)
  local own, guests, last = {}, {}, 0
  local current = monitor.active_workspace
  for _, workspace in ipairs(hl.get_workspaces()) do
    local on = workspace.monitor and workspace.monitor.name == monitor.name
    local used = workspace.windows > 0 or current and current.id == workspace.id
    if on and used and not workspace.special and workspace.id > 0 then
      local slot = workspace.id - first + 1
      local mine = slot >= 1 and slot <= SLOTS
      table.insert(mine and own or guests, { id = workspace.id, slot = mine and slot or (workspace.id - 1) % SLOTS + 1, mine = mine, workspace = workspace })
      last = mine and math.max(last, slot) or last
    end
  end
  local function by_id(a, b)
    return a.id < b.id
  end
  table.sort(own, by_id)
  table.sort(guests, by_id)

  local taken = {}
  for _, item in ipairs(own) do
    taken[item.slot] = true
  end
  -- The first after the last, or else the first there is.
  local free, first_free = nil, nil
  for slot = 1, SLOTS do
    if not taken[slot] and o.workspaces.may_open(first + slot - 1, monitor) then
      first_free = first_free or slot
      free = free or slot > last and slot or nil
    end
  end
  free = free or first_free
  if free and not (current and current.windows == 0) then
    table.insert(own, { id = first + free - 1, slot = free, mine = true, new = true })
  end
  return table.move(guests, 1, #guests, #own + 1, own)
end

-- A window's place on its monitor, how much its titlebar takes above it,
-- whether another lies over it, whether it fills the screen, and which of
-- several tabs it is.
local function described(window, monitor, filled)
  local bar, fills = 0, (window.fullscreen or 0) >= 2
  if hl.plugin.hyprbars and hl.plugin.hyprbars.frame then
    local _, top = hl.plugin.hyprbars.frame(window.address)
    bar = math.max(0, (top or 0) - (hl.get_config("general.border_size") or 0))
  end
  return string.format("%s:%d:%d:%d:%d:%d:%d:%d:%d", window.address:gsub("^0x", ""), window.at.x - monitor.x, window.at.y - monitor.y,
    window.size.x, window.size.y, bar, (has_tag(window, "reynard-tab-behind") or filled and not fills) and 1 or 0, fills and 1 or 0, tabs.tab_of(window.address) or 0)
end

local function send_windows(item, monitor)
  local parts, length = {}, 0
  local function send()
    tell("windows", item.id, table.concat(parts, ";"))
    parts, length = {}, 0
  end
  local workspace = item.workspace
  local filled = workspace and workspace.has_fullscreen and workspace.fullscreen_mode ~= 1
  -- The tiled ones are under the others.
  for _, floating in ipairs({ false, true }) do
    for _, window in ipairs(item.workspace and hl.get_workspace_windows(tostring(item.id)) or {}) do
      if window.mapped and not window.hidden and window.floating == floating then
        local part = described(window, monitor, filled)
        if length + #part > EVENT_UP_TO then
          send()
        end
        table.insert(parts, part)
        length = length + #part + 1
      end
    end
  end
  send()
end

-- The first color of a border, as the shell reads it: "#aarrggbb".
local function border_color(name)
  local border = hl.get_config("general.col." .. name)
  local color = type(border) == "table" and border.colors and border.colors[1]
  return (tostring(color or ""):gsub("^0x", "#"))
end

local function send()
  local monitor = hl.get_monitor(session.monitor)
  if not monitor then
    return M.close()
  end
  local chosen = session.list and session.list[session.index]
  local current = monitor.active_workspace and monitor.active_workspace.id
  session.list, session.index = listed(monitor), 1
  for index, item in ipairs(session.list) do
    if item.id == (chosen and chosen.id or current) then
      session.index = index
    end
  end
  local area = area_of(monitor)
  tell("begin", monitor.name, string.format("%d:%d:%d:%d", area.x, area.y, area.w, area.h),
    hl.get_config("general.border_size") or 0, border_color("active_border"), border_color("inactive_border"))
  for _, item in ipairs(session.list) do
    tell("workspace", item.id, item.slot, item.new and "" or workspace_modes.mode_of(item.workspace), item.id == current and 1 or 0, o.workspaces.label(item.id))
    if not item.new then
      send_windows(item, monitor)
    end
  end
  tell("shown", session.index, session.peeking and 1 or 0)
end

-- What is open, or where, has changed meanwhile.
local function look_again()
  if not session then
    return
  end
  turn = turn + 1
  local mine = turn
  hl.timer(function()
    if session and turn == mine then
      send()
    end
  end, { type = "oneshot", timeout = SETTLE })
end

-- Which windows there are pictures of, for Collar to say when one has drawn
-- something new, at most every so many milliseconds.
function M.watch(addresses, pause)
  if hl.plugin.hyprbars and hl.plugin.hyprbars.watch then
    hl.plugin.hyprbars.watch(session and addresses or {}, pause)
  end
end

local function leave()
  local ended = session
  session = nil
  if ended then
    M.watch({})
    views.gestures("workspaces", false)
    hl.dispatch(hl.dsp.submap("reset"))
  end
  return ended
end

-- Without going anywhere, at once.
function M.close()
  if leave() then
    tell("close")
  end
end

-- The shell has it on the screen, and takes what is typed.
local function seen()
  session.seen = true
  rest:set_enabled(false)
end

-- Without the shell nothing is shown, and the keys would stay taken.
local function give_up_after(time)
  local mine = session
  hl.timer(function()
    if session == mine and not mine.seen then
      M.close()
    end
  end, { type = "oneshot", timeout = time })
end

local function open()
  local monitor = hl.get_active_monitor()
  if session or not monitor or not monitor.active_workspace then
    return
  end
  session = { monitor = monitor.name }
  if not defined then
    defined = true
    hl.define_submap(SUBMAP, function()
      views.bind("workspaces")
      -- What is typed goes to the shell, once that is there to take it.
      rest = views.keep_the_rest()
    end)
  end
  if rest then
    rest:set_enabled(true)
  end
  hl.dispatch(hl.dsp.submap(SUBMAP))
  views.gestures("workspaces", true)
  send()
  -- Opened while the last one is still going, it is the same one.
  for _, layer in ipairs(hl.get_layers()) do
    if layer.namespace == "reynard-overview" and layer.mapped then
      seen()
    end
  end
  give_up_after(1500)
end

-- The zoom into the chosen one, which is on the screen under it by then. Its
-- layout may move windows as it comes up, so where they are now is said again.
local function land(ended, item)
  tell("go", item.id)
  hl.timer(function()
    local monitor = hl.get_monitor(ended.monitor)
    local workspace = monitor and monitor.active_workspace
    if not session and workspace and workspace.id == item.id then
      item.workspace = workspace
      tell("moved", item.id)
      send_windows(item, monitor)
    end
  end, { type = "oneshot", timeout = 16 })
end

local function go(address)
  local ended = leave()
  local item = ended and ended.list[ended.index]
  if not item then
    return
  end
  local monitor = hl.get_monitor(ended.monitor)
  local current = monitor and monitor.active_workspace
  if not current or current.id ~= item.id then
    if item.mine then
      o.workspaces.focus(item.slot, ended.monitor)()
    else
      hl.dispatch(hl.dsp.focus({ workspace = tostring(item.id) }))
    end
  end
  if address then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. address }))
  end
  land(ended, item)
end

-- While something is being looked for, that is the window that was found.
function M.finish()
  if session and session.finding then
    if session.found then
      go(session.found)
    end
  else
    go()
  end
end

-- Back to where it was opened.
local function back()
  local monitor = session and hl.get_monitor(session.monitor)
  for index, item in ipairs(monitor and session.list or {}) do
    if item.id == monitor.active_workspace.id then
      session.index = index
      return go()
    end
  end
  M.close()
end

-- Into the chosen workspace without going there, with those before and after it
-- on either side, and out again. In what is typed it is a space.
function M.peek()
  if session and session.finding then
    tell("type", " ")
  elseif session then
    session.peeking = not session.peeking
    tell("peek", session.peeking and 1 or 0)
  end
end

-- What was typed goes first, then a look inside.
function M.cancel()
  if session and session.finding then
    tell("clear")
  elseif session and session.peeking then
    M.peek()
  else
    back()
  end
end

function M.toggle()
  if session then
    return back()
  end
  -- The view of a whole Atlas or Canvas goes back first.
  if camera.away() then
    camera.close()
    hl.timer(open, { type = "oneshot", timeout = math.max(1, camera.glide_time()) })
  else
    open()
  end
end

local function choose(index)
  if session and session.list[index] and index ~= session.index then
    session.index = index
    tell("select", index)
  end
end

function M.move(direction)
  if session and session.finding then
    tell("step", (direction == "l" or direction == "u") and -1 or 1)
  elseif session and session.peeking then
    choose(session.index + (direction == "l" and -1 or direction == "r" and 1 or 0))
  elseif session then
    choose(M.beside(session.index, #session.list, direction, columns, per_page))
  end
end

-- Which of a page is chosen as it comes: where this was opened, or the first.
local function first_on(page)
  local monitor = hl.get_monitor(session.monitor)
  for index = page * per_page + 1, math.min(#session.list, (page + 1) * per_page) do
    if monitor and monitor.active_workspace and session.list[index].id == monitor.active_workspace.id then
      return index
    end
  end
  return page * per_page + 1
end

function M.turn_page(by)
  if session and session.peeking then
    choose(session.index + by)
  elseif session then
    local page = (session.index - 1) // per_page + by
    if page >= 0 and page * per_page < #session.list then
      choose(first_on(page))
    end
  end
end

-- Where a swipe that lets go ends up: a page on, a page back or where it was.
-- A flick goes the way it went, and fingers that turned back at the end don't.
function M.lands(moved, speed)
  local way = moved > 0 and 1 or -1
  if math.abs(speed) >= FLICK then
    return speed * way > 0 and way or 0
  end
  return math.abs(moved) >= .5 and way or 0
end

-- A gesture that is followed. `begin` answers whether it counts, `along` how far
-- a movement goes the way it is for, `move` gets how much of the whole way that
-- is by now, and `let_go` which way it ends.
local function followed(begin, along, move, let_go)
  local held, moved, speed, last
  return {
    start = function(event)
      held, moved, speed, last = begin() and session or nil, 0, 0, event.time_ms
    end,
    update = function(event)
      if not held or held ~= session then
        return
      end
      local by = along(event.delta)
      moved = math.max(-1, math.min(1, moved + by / hl.get_config("gestures.workspace_swipe_distance")))
      speed = speed * .6 + by / math.max(1, event.time_ms - last) * .4
      last = event.time_ms
      move(moved)
    end,
    finish = function(event)
      if held and held == session then
        if event.time_ms - last > RESTED then
          speed = 0
        end
        let_go(event.cancelled and 0 or M.lands(moved, speed))
      end
      held = nil
    end,
  }
end

-- The pages, or the row, under the fingers.
function M.swipe()
  -- The one a page or a place further, if there is any.
  local function next_to(way)
    if session.peeking then
      return session.list[session.index + way] and session.index + way
    end
    local page = (session.index - 1) // per_page + way
    return page >= 0 and page * per_page < #session.list and first_on(page)
  end
  return followed(function() return session end, function(delta) return -delta.x end, function(moved)
    local way = moved > 0 and 1 or -1
    if not next_to(way) then
      moved = way * GIVE * (1 - math.exp(-2 * math.abs(moved)))
    end
    tell("drag", string.format("%.4f", moved))
  end, function(way)
    session.index = way ~= 0 and next_to(way) or session.index
    tell("drop", session.index)
  end)
end

local function zoom(to)
  tell("zoom", string.format("%.4f", to))
end

-- The zoom out of the desktop, by fingers going up.
function M.rise()
  return followed(function()
    if session or camera.away() then
      M.toggle()
      return false
    end
    open()
    return session
  end, function(delta) return -delta.y end, function(moved)
    zoom(math.max(0, moved))
  end, function(way)
    if way > 0 then
      tell("zoomed")
    else
      back()
    end
  end)
end

-- From a look inside back to all of them, by fingers going up.
function M.step_back()
  return followed(function() return session and session.peeking end, function(delta) return -delta.y end, function(moved)
    tell("peekout", string.format("%.4f", math.max(0, moved)))
  end, function(way)
    session.peeking = way <= 0
    tell("peek", session.peeking and 1 or 0)
  end)
end

-- And the one into the chosen workspace, by fingers going down.
function M.sink()
  return followed(function() return session end, function(delta) return delta.y end, function(moved)
    zoom(1 - math.max(0, moved))
  end, function(way)
    if way > 0 then
      M.finish()
    end
    -- Still here, also when nothing was found to go to.
    if session then
      tell("zoomed")
    end
  end)
end

-- The number of a workspace goes to it, there or not. In something that is
-- typed it is a number like any other.
function M.go_to(slot)
  if not session then
    return
  end
  if session.finding then
    return tell("type", slot % 10)
  end
  for index, item in ipairs(session.list) do
    if item.mine and item.slot == slot then
      session.index = index
      return go()
    end
  end
  table.insert(session.list, { id = o.workspaces.workspace_id(hl.get_monitor(session.monitor), slot), slot = slot, mine = true })
  session.index = #session.list
  go()
end

-- What the shell calls, for the mouse and as it knows how they are arranged.
function M.pick(id, done, address)
  for index, item in ipairs(session and session.list or {}) do
    if item.id == id then
      choose(index)
      if done then
        go(address)
      end
      return
    end
  end
end

-- Whether something is being looked for, and the window that was found.
function M.finding(on, address)
  if session then
    session.finding, session.found = on, address
  end
end

-- Takes a window to another workspace, and stays here.
function M.carry(address, id)
  for _, item in ipairs(session and session.list or {}) do
    if item.id == id then
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false, window = "address:" .. address }))
    end
  end
end

-- The bar and the dock have been asked above a window that hides them.
function M.wake()
  if hl.plugin.hyprbars and hl.plugin.hyprbars.wake then
    hl.plugin.hyprbars.wake()
  end
end

function M.arranged(across, on_page)
  columns, per_page = across, on_page
end

-- Another workspace came up on its own, as from the bar: that one it is.
local function follow(workspace)
  if not session or not workspace or not workspace.monitor or workspace.monitor.name ~= session.monitor then
    return
  end
  for index, item in ipairs(session.list) do
    if item.id == workspace.id then
      session.index = index
      return go()
    end
  end
  M.close()
end

function M.set_up()
  o.overview = M
  o.bind_expressions[M.toggle] = "o.overview.toggle()"
  -- Pressed again it closes, whichever keys it is bound to.
  o.bind_universal[M.toggle] = true
  for _, event in ipairs({ "window.open", "window.close", "window.move_to_workspace", "monitor.added", "monitor.removed" }) do
    hl.on(event, look_again)
  end
  views.free_keys(SUBMAP, function() return session end)
  hl.on("workspace.active", follow)
  hl.on("layer.opened", function(layer)
    if layer.namespace == "reynard-overview" and session then
      seen()
    end
  end)
  hl.on("layer.closed", function(layer)
    if layer.namespace ~= "reynard-overview" or not session then
      return
    end
    -- If its monitor went, the shell would open it again on another. Else it may
    -- be the last one going, just as this one is asked for.
    if not hl.get_monitor(session.monitor) then
      return M.close()
    end
    session.seen = false
    rest:set_enabled(true)
    give_up_after(700)
  end)
end

return M
