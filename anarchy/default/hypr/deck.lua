-- Deck: one window in front, and the others behind it like cards, each showing a
-- bar above the last with its app's name. A click on an edge, an arrow or four fingers bring
-- another to the front.

local paths = require("default.hypr.paths")

local M = {}

-- Without Collar, which draws the bars, a bare edge is enough.
local BARE_EDGE = 14
local NARROWER = 22
local MOST_EDGES = 3
local CARDS_FILE = paths.state_home .. "/anarchy/deck-cards"
local BEHIND_TAG = "anarchy-deck-behind"

local workspaces = {}
-- How many cards show an edge behind the one in front.
local shown_edges = MOST_EDGES

function M.cards(count)
  if not count or count < 0 or count > MOST_EDGES then
    return false
  end
  shown_edges = math.floor(count)
  for _, state in pairs(workspaces) do
    state.stacked = nil
  end
  return true
end

-- The windows of a group share one card, known by the first of them.
local function id_of(window)
  local members = window and window.group and window.group.members
  local first = type(members) == "table" and members[1] or window
  return first and first.address
end

-- The cards from the front to the back, with what closed taken out and what
-- opened, or was gone to, in front.
function M.sync(cards, ids, active)
  local present, known, synced = {}, {}, {}
  for _, id in ipairs(ids) do
    present[id] = true
  end
  for _, id in ipairs(cards) do
    known[id] = true
    if present[id] then
      table.insert(synced, id)
    end
  end
  for _, id in ipairs(ids) do
    if not known[id] then
      table.insert(synced, 1, id)
    end
  end
  if present[active] and synced[1] ~= active then
    for index, id in ipairs(synced) do
      if id == active then
        table.remove(synced, index)
        break
      end
    end
    table.insert(synced, 1, active)
  end
  return synced
end

-- Every card is the same size but for its sides, so little changes as they are
-- gone through. Those too far back to show an edge lie under the last that does.
-- Hyprland keeps `gap` free around a window except where it touches the edge of
-- the screen, so the ones that don't reach the top move up by it to be even.
function M.boxes(count, area, edge, gap)
  gap = gap or 0
  edge = edge or BARE_EDGE
  local edges = math.min(count - 1, shown_edges)
  local boxes = {}
  for index = 1, count do
    local back = math.min(index - 1, edges)
    boxes[index] = {
      x = area.x + back * NARROWER,
      y = area.y + (edges - back) * edge - (back < edges and gap or 0),
      w = area.w - 2 * back * NARROWER,
      -- As much taller as its bar, so an app keeps its height in front and behind.
      h = area.h - (edges - math.min(back, 1)) * edge + (back < edges and gap or 0),
    }
  end
  return boxes
end

-- Hyprland draws and clicks windows in this order. It is changed once the layout
-- is done, as changing it lays the windows out again.
local function stack(state)
  local order = table.concat(state.cards, " ")
  if state.stacked == order then
    return
  end
  state.stacked = order
  hl.timer(function()
    for index = #state.cards, 1, -1 do
      local window = "address:" .. (state.windows[state.cards[index]] or "")
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
      local last = shown_edges + 1
      for tag, on in pairs({
        [BEHIND_TAG] = index > 1,
        ["anarchy-deck-last"] = index > 1 and index == last and #state.cards > last,
        ["anarchy-deck-covered"] = index > last,
      }) do
        hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. tag, window = window }))
      end
    end
  end, { type = "oneshot", timeout = 1 })
end

local function inner_gap()
  local gaps = hl.get_config("general.gaps_in")
  return tonumber(type(gaps) == "table" and gaps.top or gaps) or 0
end

local function recalculate(ctx)
  local first = ctx.targets[1] and ctx.targets[1].window
  if not first or not first.workspace then
    return
  end
  local key = tostring(first.workspace.id)
  local state = workspaces[key]

  local ids, targets, windows, active = {}, {}, {}, nil
  for _, target in ipairs(ctx.targets) do
    local id = id_of(target.window)
    if id then
      table.insert(ids, id)
      targets[id], windows[id] = target, target.window
      if target.window.active then
        active = id
      end
    end
  end
  if not state then
    -- A config reload forgets the cards but not when each was last used.
    state = { cards = {} }
    workspaces[key] = state
    table.sort(ids, function(a, b) return windows[a].focus_history_id > windows[b].focus_history_id end)
  end

  state.cards = M.sync(state.cards, ids, active)
  state.windows = {}
  local boxes = M.boxes(#state.cards, ctx.area, hl.get_config("plugin.hyprbars.card_height"), inner_gap())
  for index, id in ipairs(state.cards) do
    state.windows[id] = windows[id].address
    targets[id]:place(boxes[index])
  end
  stack(state)
end

local function deck_of(window)
  local workspace = window and not window.floating and (window.fullscreen or 0) == 0 and window.workspace
  local state = workspace and workspace.tiled_layout == "lua:deck" and workspaces[tostring(workspace.id)]
  return state, state and id_of(window)
end

-- Collar keeps the pointer off the cards behind. This can't wait for the rest of
-- the stacking: with focus following the mouse, the pointer would still find only
-- the card that was in front, and bring it back.
local function trade_places(state, front, behind)
  hl.dispatch(hl.dsp.window.tag({ tag = "-" .. BEHIND_TAG, window = "address:" .. (state.windows[front] or "") }))
  if behind and state.windows[behind] then
    hl.dispatch(hl.dsp.window.tag({ tag = "+" .. BEHIND_TAG, window = "address:" .. state.windows[behind] }))
  end
end

-- Right and up take the next card, and send this one to the back; left and down
-- bring the last one round again. Answers whether there was a card to go to.
function M.flip(direction)
  local state = deck_of(hl.get_active_window())
  if not state or #state.cards < 2 then
    return false
  end
  local cards = state.cards
  local before = cards[1]
  if direction == "r" or direction == "u" then
    table.insert(cards, table.remove(cards, 1))
  else
    table.insert(cards, 1, table.remove(cards))
  end
  trade_places(state, cards[1], before)
  hl.dispatch(hl.dsp.focus({ window = "address:" .. state.windows[cards[1]] }))
  hl.dispatch(hl.dsp.layout("flip"))
  return true
end

-- The cards in the order of these windows, from the front to the back. The workspace
-- has to be the one shown.
function M.order(id, addresses)
  local state = workspaces[tostring(id)]
  if not state then
    return
  end
  local cards = {}
  for _, address in ipairs(addresses) do
    for _, card in ipairs(state.cards) do
      if state.windows[card] == address then
        table.insert(cards, card)
      end
    end
  end
  if #cards == #state.cards then
    state.cards = cards
    for index = 2, #cards do
      trade_places(state, cards[1], cards[index])
    end
    hl.dispatch(hl.dsp.focus({ window = "address:" .. state.windows[cards[1]] }))
    hl.dispatch(hl.dsp.layout("order"))
  end
end

-- Two workspaces trade numbers.
function M.trade(a, b)
  workspaces[a], workspaces[b] = workspaces[b], workspaces[a]
end

function M.left(id)
  if workspaces[id] then
    workspaces[id].stacked = nil
  end
end

function M.set_up()
  local file = io.open(CARDS_FILE, "r")
  if file then
    M.cards(tonumber(file:read("l") or ""))
    file:close()
  end
  hl.layout.register("deck", {
    recalculate = recalculate,
    -- Any message is a reason to lay the windows out again, and nothing more.
    layout_msg = function()
      return true
    end,
  })
  -- The pointer crosses the edges on its way to the bar.
  hl.window_rule({ match = { tag = BEHIND_TAG }, no_follow_mouse = true })
  hl.on("window.active", function(window)
    local state, id = deck_of(window)
    if state and state.cards[1] ~= id then
      trade_places(state, id, state.cards[1])
      hl.dispatch(hl.dsp.layout("front"))
    end
  end)
end

return M
