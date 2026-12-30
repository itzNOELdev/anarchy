-- Windows that share one place, of which one is seen. Collar draws a tab for
-- each, and Hyprland is told which lies on top.

local M = {}

local BEHIND_TAG = "anarchy-tab-behind"
-- Collar keeps the pointer off windows with this one.
local PASSED_TAG = "anarchy-deck-behind"
local TAB_TAG = "anarchy-tab"

local shown = {}
-- Which tab of its place each window is.
local places = {}
local ruled = false

function M.has_tag(window, name)
  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == name then
      return true
    end
  end
  return false
end

local function tell_collar(place, windows)
  if hl.plugin.hyprbars and hl.plugin.hyprbars.set_tabs then
    hl.plugin.hyprbars.set_tabs(place, windows)
  end
end

-- One that went elsewhere, as to the scratchpad, is no tab of anything any more.
local function let_go(before)
  hl.timer(function()
    for address in pairs(before or {}) do
      local window = not M.tab_of(address) and hl.get_window("address:" .. address)
      for _, tag in ipairs(window and { TAB_TAG, BEHIND_TAG, PASSED_TAG } or {}) do
        -- A Deck has the last of them for its own cards.
        local own = tag == PASSED_TAG and window.workspace and window.workspace.tiled_layout == "lua:deck"
        if not own and M.has_tag(window, tag) then
          hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = "address:" .. address }))
        end
      end
    end
  end, { type = "oneshot", timeout = 1 })
end

-- Called while Hyprland lays windows out, and done right after, as changing
-- which is on top lays them out again.
function M.show(place, windows, front)
  local list = { table.unpack(windows) }
  local now = table.concat(list, " ") .. " " .. tostring(front)
  if shown[place] == now then
    return
  end
  shown[place] = now
  let_go(places[place])
  places[place] = {}
  for index, address in ipairs(#list > 1 and list or {}) do
    places[place][address] = index
  end
  hl.timer(function()
    if shown[place] ~= now then
      return
    end
    -- A window under another isn't there for the pointer, nor seen through it.
    -- Made now, so that it comes after every other rule about their opacity.
    if not ruled then
      ruled = true
      hl.window_rule({ match = o.tagged(BEHIND_TAG), no_follow_mouse = true, opaque = false, opacity = "0.0 override 0.0 override 0.0 override" })
    end
    tell_collar(place, #list > 1 and list or {})
    for _, address in ipairs(list) do
      local name = "address:" .. address
      local window = hl.get_window(name)
      for tag, on in pairs({
        [TAB_TAG] = #list > 1,
        [BEHIND_TAG] = address ~= front,
        [PASSED_TAG] = address ~= front,
      }) do
        if window and M.has_tag(window, tag) ~= on then
          hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. tag, window = name }))
        end
      end
    end
    if front and #list > 1 then
      hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. front }))
    end
  end, { type = "oneshot", timeout = 1 })
end

-- The number of a window's tab, or nothing if it has its place to itself.
function M.tab_of(address)
  for _, tabs in pairs(places) do
    if tabs[address] then
      return tabs[address]
    end
  end
end

function M.forget(place)
  if shown[place] then
    let_go(places[place])
    shown[place], places[place] = nil, nil
    tell_collar(place, {})
  end
end

return M
