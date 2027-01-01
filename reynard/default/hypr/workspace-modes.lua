-- Workspace modes for reynard-hyprland-workspace-layout-toggle.
--
-- Hyprland has dwindle and scrolling as tiled layouts, and default/hypr/layouts.lua
-- adds orbit, grid and atlas, but nothing floats a whole workspace: Hyprland reports a
-- workspace's `tiledLayout` and takes an unknown layout name in silence, falling
-- back to dwindle. So floating is applied to the windows themselves.
--
-- Ending the mode has to tile the windows the mode floated and only those, so
-- each one is tagged. The tag lives on the window: it dies with it, follows it
-- between workspaces, and survives the config reload that a monitor being
-- plugged in performs, none of which a table on this side would do.
--
-- Every window on a floating workspace also carries a second tag, whether the
-- mode floated it or it was floating already. Shadows and full opacity follow
-- that tag, so a window carried out to a tiled workspace loses them.
--
-- Titlebars are not tied to the mode: every floating window gets one, on any
-- workspace, so a dialog or a window floated with Super + T can be dragged by
-- it too.

require("default.hypr.helpers")
local canvas = require("default.hypr.canvas")
local layouts = require("default.hypr.layouts")
local paths = require("default.hypr.paths")
local session = require("default.hypr.session")
local snap = require("default.hypr.snap")
local tiling = require("default.hypr.tiling")

local FLOATED_TAG = "reynard-mode-floated"
local WORKSPACE_TAG = "reynard-floating-workspace"
local MAIN_TAG = "reynard-mode-main"
local CANVAS_TAG = "reynard-canvas"
local OPENED_TAG = "reynard-mode-opened"
local OPEN_RULE = "reynard-floating-open-"
local LAST_WORKSPACE = 2147483647
local TITLEBARS = "/usr/lib64/collar/collar.so"
local TITLEBAR_TAG = "reynard-titlebar"
local TITLEBAR_HEIGHT = 30
local CASCADE_STEP = 36
local CASCADE_SLOTS = 4
local IN_PLACE_INSET = 10
local LONE_SHARE = 0.8

local M = {}

local modes = {}
local default_mode = nil
local watching = false
-- Set up once per config load, on the first floating workspace.
local floating_ready = false
local set_up_floating
local cascade = 0
local open_rules = 0

local function set_floating(window, floating)
  hl.dispatch(hl.dsp.window.float({ action = floating and "on" or "off", window = window }))
end

local function set_claimed(window, claimed)
  hl.dispatch(hl.dsp.window.tag({ tag = (claimed and "+" or "-") .. FLOATED_TAG, window = window }))
end

local function set_on_floating_workspace(window, on, on_canvas)
  hl.dispatch(hl.dsp.window.tag({ tag = (on and "+" or "-") .. WORKSPACE_TAG, window = window }))
  if on_canvas or o.has_tag(window, CANVAS_TAG) then
    hl.dispatch(hl.dsp.window.tag({ tag = (on_canvas and "+" or "-") .. CANVAS_TAG, window = window }))
  end
end

local function claimed()
  local addresses = {}

  for _, window in ipairs(hl.get_windows({ tag = FLOATED_TAG })) do
    addresses[window.address] = true
  end

  return addresses
end

-- A canvas is a floating workspace without edges (canvas.lua).
local function floats(mode)
  return mode == "floating" or mode == "canvas"
end

-- The layout a workspace shows, as reynard-hyprland-workspace-layout-toggle
-- names it: "dwindle" is Tiling, whichever way that arranges its windows.
function M.mode_of(workspace)
  local mode = modes[tostring(workspace.id)] or default_mode or (workspace.tiled_layout or "dwindle"):gsub("^lua:", "")
  return mode == "master" and "dwindle" or mode
end

function M.floats(workspace)
  return floats(M.mode_of(workspace))
end

snap.set_up(M.floats)

-- The workspaces Hyprland has been told a way of tiling. It can't be told to
-- forget one, so each is told again when the default changes.
local told = {}

-- Hyprland makes the last window it is given the main one, which on the way to
-- master would be the smallest. The first is the large one and stays that. It
-- lays them out a moment after it is told.
local SWITCHED_MS = 50
local new_status, switches = nil, 0

local function keep_main()
  new_status = new_status or hl.get_config("master.new_status")
  if not new_status then
    return
  end
  hl.config({ master = { new_status = "slave" } })
  switches = switches + 1
  local this = switches
  hl.timer(function()
    if this == switches then
      hl.config({ master = { new_status = new_status } })
      new_status = nil
    end
  end, { type = "oneshot", timeout = SWITCHED_MS })
end

local function tile(workspace)
  local way = tiling.way(workspace)
  if way == "master" and #hl.get_workspace_windows(workspace) > 1 then
    keep_main()
  end
  told[workspace] = true
  hl.workspace_rule({ workspace = workspace, layout = way })
end

local function tiles(id)
  local mode = modes[id] or default_mode or hl.get_config("general.layout")
  return mode == "dwindle" or mode == "master"
end

local function sync_tiling(workspace)
  if workspace ~= "default" then
    if tiles(workspace) then
      tile(workspace)
    end
    return
  end
  for _, other in ipairs(hl.get_workspaces()) do
    if other.id > 0 then
      told[tostring(other.id)] = true
    end
  end
  for id in pairs(told) do
    if tiles(id) and not tiling.own(id) then
      tile(id)
    end
  end
  if tiles("default") then
    hl.config({ general = { layout = tiling.way("default") } })
  end
end

tiling.on_change(sync_tiling)

local LAYOUTS_DIR = paths.state_home .. "/reynard/workspace-layouts/"

local function saved_layout(id)
  local file = io.open(LAYOUTS_DIR .. id .. ".lua", "r")
  local text = file and file:read("a")
  if file then
    file:close()
  end
  return text
end

local function save_layout(id, text)
  if not text then
    os.remove(LAYOUTS_DIR .. id .. ".lua")
    return
  end
  local file = io.open(LAYOUTS_DIR .. id .. ".lua", "w")
  if file then
    file:write((text:gsub('workspace = "%d+"', 'workspace = "' .. id .. '"')))
    file:close()
  end
end

-- Special workspaces, such as the scratchpad, and named ones, which report a
-- negative id, keep whatever state a window arrived with.
local function floating_workspace(id)
  id = tonumber(id)

  if not id or id < 1 then
    return false
  end

  local mode = modes[tostring(id)]
  if mode then
    return floats(mode)
  end

  return floats(default_mode)
end

local function canvas_workspace(id)
  id = tonumber(id)
  return id ~= nil and id >= 1 and (modes[tostring(id)] or default_mode) == "canvas"
end

local function sync_canvas()
  local default, listed = default_mode == "canvas", {}
  for id, mode in pairs(modes) do
    if tonumber(id) and (mode == "canvas") ~= default then
      table.insert(listed, tonumber(id))
    end
  end
  canvas.set(default, listed, canvas_workspace)
end

local function anything_floats()
  if floats(default_mode) then
    return true
  end

  for _, mode in pairs(modes) do
    if floats(mode) then
      return true
    end
  end

  return false
end

-- How far a cascaded window sits from the centre of its monitor, each one a
-- step down and to the right of the last. A step clears the titlebar of the
-- window beneath. The cascade starts at the centre and only goes down: a step
-- up would lift the titlebar under the bar on a short screen.
local function cascade_offset()
  return cascade * CASCADE_STEP
end

-- The part of a monitor windows have to themselves, in the layout's own
-- coordinates. Round like Hyprland so tiles at a fractionally scaled edge
-- still fit inside it.
local function usable_area(monitor)
  local width = math.floor(monitor.width / monitor.scale + 0.5)
  local height = math.floor(monitor.height / monitor.scale + 0.5)

  if (monitor.transform or 0) % 2 == 1 then
    width, height = height, width
  end

  local reserved = monitor.reserved or {}
  return {
    x = (monitor.x or 0) + (reserved.left or 0),
    y = (monitor.y or 0) + (reserved.top or 0),
    width = width - (reserved.left or 0) - (reserved.right or 0),
    height = height - (reserved.top or 0) - (reserved.bottom or 0),
  }
end

-- A workspace floated with windows on it keeps its arrangement: each window
-- comes loose where it was tiled, drawn in a little and lowered to make room
-- for its titlebar, so nothing lands on top of anything else.
--
-- That only holds for a window sharing the screen. One that had nearly all of
-- it -- alone, as a full column, or just carried in to a workspace where
-- nothing else is tiled -- and one not wholly in view take a comfortable size
-- in the middle instead, stepped from the last so they do not stack exactly on
-- each other.
local function place(window, spot)
  local monitor = window.monitor
  if not monitor or not monitor.width then
    return
  end

  local area = usable_area(monitor)
  local in_view = spot.x >= area.x and spot.x + spot.width <= area.x + area.width
    and spot.y >= area.y and spot.y + spot.height <= area.y + area.height
  local fills = spot.width > area.width * LONE_SHARE and spot.height > area.height * LONE_SHARE

  if in_view and not fills then
    local titlebar = hl.plugin and hl.plugin.hyprbars and TITLEBAR_HEIGHT or 0
    hl.dispatch(hl.dsp.window.resize({
      x = spot.width - IN_PLACE_INSET * 2,
      y = spot.height - IN_PLACE_INSET * 2 - titlebar,
      relative = false,
      window = window,
    }))
    hl.dispatch(hl.dsp.window.move({
      x = spot.x + IN_PLACE_INSET,
      y = spot.y + IN_PLACE_INSET + titlebar,
      relative = false,
      window = window,
    }))
    return
  end

  hl.dispatch(hl.dsp.window.resize({
    x = math.min(1100, math.floor(area.width * 0.64)),
    y = math.min(760, math.floor(area.height * 0.68)),
    relative = false,
    window = window,
  }))
  hl.dispatch(hl.dsp.window.center({ window = window }))

  local step = cascade_offset()
  hl.dispatch(hl.dsp.window.move({ x = step, y = step, relative = true, window = window }))
  cascade = (cascade + 1) % CASCADE_SLOTS
end

-- A window already floating on its own account -- an app with a float rule of
-- its own, a dialog, one popped out with SUPER + T -- is left unclaimed, so it
-- is still floating when the mode ends. A fullscreen window is left as it is.
--
-- Every tiled window is claimed before any of them is floated: floating one
-- member of a group floats the rest, and a single pass would then find those
-- already floating and leave them to be stranded when the mode ends. Each
-- one's tiled spot is read then too, as the rest of the workspace is laid out
-- again each time a window leaves it.
local function float_for_mode(windows, workspace)
  local claiming = {}

  for _, window in ipairs(windows) do
    set_on_floating_workspace(window, true, canvas_workspace(workspace and workspace.id or window.workspace and window.workspace.id))

    if not window.floating and (window.fullscreen or 0) == 0 then
      set_claimed(window, true)
      table.insert(claiming, {
        window = window,
        spot = { x = window.at.x, y = window.at.y, width = window.size.x, height = window.size.y },
      })
    end
  end

  for _, claim in ipairs(claiming) do
    set_floating(claim.window, true)
    place(claim.window, claim.spot)
  end
end

-- A pinned window is one the user asked to keep above everything, and tiling it
-- would unpin it as well, so the mode leaves it be.
local function tile_for_mode(window, mine)
  set_on_floating_workspace(window, false)

  if not mine[window.address] or window.pinned then
    return
  end

  snap.forget(window)
  set_claimed(window, false)
  set_floating(window, false)
end

-- The floating workspaces as ranges of ids, for window rules to match.
local function floating_ranges()
  local ranges = {}

  if floats(default_mode) then
    local tiled = {}
    for id, mode in pairs(modes) do
      local n = tonumber(id)
      if n and n >= 1 and not floats(mode) then
        table.insert(tiled, n)
      end
    end
    table.sort(tiled)

    local from = 1
    for _, n in ipairs(tiled) do
      if n > from then
        table.insert(ranges, { from, n - 1 })
      end
      from = n + 1
    end
    table.insert(ranges, { from, LAST_WORKSPACE })
  else
    for id, mode in pairs(modes) do
      local n = tonumber(id)
      if n and n >= 1 and floats(mode) then
        table.insert(ranges, { n, n })
      end
    end
    table.sort(ranges, function(a, b) return a[1] < b[1] end)
  end

  return ranges
end

-- The size the mode gives a window, and where it opens: centered, and stepped
-- from the last one so windows opened one after another do not stack exactly
-- on each other. The window's own size is not settled when the rule places it,
-- so the position is worked out from the size the rule gives it.
local OPEN_WIDTH = "min(1100,monitor_w*0.64)"
local OPEN_HEIGHT = "min(760,monitor_h*0.68)"

local function open_position()
  local step = cascade_offset()
  return string.format("(monitor_w-%s)/2+(%d) (monitor_h-%s)/2+(%d)", OPEN_WIDTH, step, OPEN_HEIGHT, step)
end

-- Matches every window but those of apps with float rules of their own,
-- directly or through a tag a float rule matches.
local function not_floating_on_their_own(match)
  local floating = o.floating_apps or { class = {}, title = {}, tags = {}, tagged = {} }
  local excluded = { class = {}, title = {} }
  for _, key in ipairs({ "class", "title" }) do
    for _, pattern in ipairs(floating[key]) do
      table.insert(excluded[key], pattern)
    end
  end
  for tag in pairs(floating.tags) do
    for _, tagged in ipairs(floating.tagged[tag] or {}) do
      table.insert(excluded[tagged.key], tagged.pattern)
    end
  end

  for _, key in ipairs({ "class", "title" }) do
    local patterns = excluded[key]
    if #patterns > 0 then
      local alternatives = {}
      for _, pattern in ipairs(patterns) do
        table.insert(alternatives, "(?:" .. pattern .. ")")
      end
      match[key] = "negative:" .. table.concat(alternatives, "|")
    end
  end
  return match
end

-- A window opening on a floating workspace floats from its first frame, at the
-- size the mode gives it, so it pops in from its own middle the way a tiled
-- window does, instead of opening tiled and shrinking into place. Modal
-- dialogs, and apps with float rules of their own, float on their own account
-- and are left to it, at their own size and outside the mode's claim.
local function sync_open_rules()
  local ranges = floating_ranges()

  for i, range in ipairs(ranges) do
    hl.window_rule({
      name = OPEN_RULE .. i,
      enabled = true,
      match = not_floating_on_their_own({ workspace = string.format("r[%d-%d]", range[1], range[2]), modal = false }),
      float = true,
      size = OPEN_WIDTH .. " " .. OPEN_HEIGHT,
      move = open_position(),
      tag = "+" .. OPENED_TAG,
    })
  end

  for i = #ranges + 1, open_rules do
    hl.window_rule({ name = OPEN_RULE .. i, enabled = false })
  end

  open_rules = math.max(open_rules, #ranges)
end

-- Personal rules can follow saved workspace modes in hyprland.lua. Keep the
-- exclusions current before their first window opens, including tag rules.
o.floating_apps_changed = sync_open_rules

-- A rule's tag leaves with the rule, so a window the open rule floated is
-- claimed for good as it opens, and the mode tiles it again when it ends. A
-- rule's tags are listed with a trailing "*", and a strict tag query passes
-- them over, so the window's own list is read.
local function claim_opened(window)
  if o.has_tag(window, OPENED_TAG) then
    set_claimed(window, true)
    -- The next window the rule opens steps on from this one.
    if window.workspace and canvas_workspace(window.workspace.id) then
      canvas.opened(window)
      return
    end
    cascade = (cascade + 1) % CASCADE_SLOTS
    sync_open_rules()
  end
end

-- A maximized window has a floating workspace to itself until another one
-- opens there, which brings it back to its own size so the two can share it.
local function unmaximize_others(window)
  local id = window.workspace and window.workspace.id
  if not floating_workspace(id) then
    return
  end

  for _, other in ipairs(hl.get_workspace_windows(tostring(id))) do
    if other.address ~= window.address and (other.fullscreen or 0) == 1 then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = other }))
    end
  end
end

-- The workspace is passed in when a window is still on its way to it.
local function arrange(windows, workspace)
  local floating = {}
  local mine = claimed()

  for _, window in ipairs(windows) do
    local id = tonumber(workspace and workspace.id or (window.workspace and window.workspace.id))

    if id and id >= 1 then
      layouts.unmark(window, modes[tostring(id)] or default_mode)
      if floating_workspace(id) then
        table.insert(floating, window)
      else
        tile_for_mode(window, mine)
      end
    end
  end

  float_for_mode(floating, workspace)
end

-- Windows arrive by opening and by being carried in, and a window rule only ever
-- fires for the first. One carried back out gives up the floating the mode gave
-- it rather than staying floating somewhere that tiles.
local function watch()
  if watching then
    return
  end

  watching = true

  hl.on("window.open", function(window)
    claim_opened(window)
    unmaximize_others(window)
    arrange({ window })
  end)

  -- A move is still being committed when this fires, and changing the window's
  -- floating state underneath it loses the move. Let it land first.
  hl.on("window.move_to_workspace", function(window, workspace)
    hl.timer(function()
      arrange({ window }, workspace)
    end, { type = "oneshot", timeout = 1 })
  end)

  -- A fullscreen window is left as it is, so it is arranged once it comes back
  -- out: a tiled one leaving fullscreen on a floating workspace floats then.
  hl.on("window.fullscreen", function(window)
    hl.timer(function()
      arrange({ window })
    end, { type = "oneshot", timeout = 1 })
  end)
end

-- The main window of a workspace that goes from master to floating says so, to be
-- that again when it comes back.
local function mark_main(windows)
  local main, largest = nil, 0
  for _, window in ipairs(windows) do
    if window.workspace.tiled_layout == "master" and not window.floating and window.size.x * window.size.y > largest then
      main, largest = window, window.size.x * window.size.y
    end
  end
  if main then
    hl.dispatch(hl.dsp.window.tag({ tag = "+" .. MAIN_TAG, window = main }))
  end
end

local function put_main_first(windows)
  for index, window in ipairs(windows) do
    if o.has_tag(window, MAIN_TAG) then
      hl.dispatch(hl.dsp.window.tag({ tag = "-" .. MAIN_TAG, window = window }))
      table.insert(windows, 1, table.remove(windows, index))
    end
  end
end

function o.workspace_mode(spec)
  watch()

  -- The default for every workspace that has no mode of its own, chosen under
  -- Appearance > Workspace Layout. A tiled default is Hyprland's own
  -- layout; a floating one is arranged once the saved modes have all loaded.
  if spec.default then
    default_mode = spec.default
    if not floats(spec.default) then
      hl.config({ general = { layout = spec.default == "dwindle" and tiling.way("default") or layouts.hyprland_name(spec.default) } })
    end
    sync_open_rules()
    sync_canvas()
    if anything_floats() then
      set_up_floating()
    end
    return
  end

  local workspace = tostring(spec.workspace)

  -- Floating keeps whatever tiled layout the workspace had, so nothing has to be
  -- chosen for it on the way back out.
  local windows = hl.get_workspace_windows(workspace)
  if floats(spec.mode) and not floating_workspace(workspace) then
    mark_main(windows)
  end
  if not floats(spec.mode) then
    -- They are tiled one by one, the first as the main one.
    put_main_first(windows)
  end
  if spec.mode == "dwindle" then
    tile(workspace)
  elseif not floats(spec.mode) then
    hl.workspace_rule({ workspace = workspace, layout = layouts.hyprland_name(spec.mode) })
  end

  local was_canvas = canvas_workspace(workspace)
  modes[workspace] = spec.mode
  layouts.left(workspace, spec.mode)
  sync_canvas()
  if was_canvas and spec.mode ~= "canvas" then
    canvas.ended(workspace)
  end

  if anything_floats() then
    set_up_floating()
  end

  arrange(windows)
  sync_open_rules()
end

-- A workspace is about to change its number, as when its monitor is unplugged and
-- it joins those of another (monitor-workspaces.lua). What is kept under the two
-- numbers changes places, so it takes its layout along and finds it again as it
-- goes back. Answers what is to be done once it has its new number.
local function trade(old, new)
  old, new = tostring(old), tostring(new)
  modes[old], modes[new] = modes[new], modes[old]
  told[old], told[new] = true, true
  local before, after = saved_layout(old), saved_layout(new)
  if before or after then
    save_layout(old, after)
    save_layout(new, before)
  end
  layouts.trade(old, new)
  for _, id in ipairs({ old, new }) do
    local mode = modes[id] or default_mode
    if tiles(id) then
      tile(id)
    elseif mode and not floats(mode) then
      hl.workspace_rule({ workspace = id, layout = layouts.hyprland_name(mode) })
    end
  end
end

local function traded()
  session.write()
  hl.dispatch(hl.dsp.exec_cmd("reynard-shell -q reynard.workspaces refresh; reynard-shell -q reynard.dock refresh"))
end

function o.workspace_trades(old, new)
  trade(old, new)
  sync_canvas()
  sync_open_rules()
  return function()
    if watching then
      arrange(hl.get_workspace_windows(tostring(new)))
    end
    traded()
  end
end

-- The same for `count` workspaces after each of two numbers, as when two monitors
-- trade all of theirs.
function o.workspace_sets_trade(left, right, count)
  for slot = 1, count do
    trade(left + slot, right + slot)
  end
  sync_canvas()
  sync_open_rules()
  traded()
end

local function theme_colors()
  local colors = {}
  -- reynard-theme-set writes the current theme under ~/.local/state whatever
  -- XDG_STATE_HOME says, and Hyprland loads the theme's own config from there.
  local file = io.open(paths.home .. "/.local/state/reynard/current/theme/colors.toml", "r")

  if file then
    for line in file:lines() do
      local key, value = line:match('^%s*([%w_]+)%s*=%s*"#(%x%x%x%x%x%x)"')
      if key then
        colors[key] = "rgb(" .. value .. ")"
      end
    end

    file:close()
  end

  local background = colors.background or "rgb(1a1b26)"
  -- A titlebar in the window's own background color runs into the window, so it
  -- takes the theme's raised surface. Themes that make that the background too
  -- fall back to their selection color.
  local titlebar = colors.lighter_background
  if not titlebar or titlebar == background then
    titlebar = colors.selection or background
  end

  return {
    background = background,
    foreground = colors.foreground or "rgb(c0caf5)",
    titlebar = titlebar,
  }
end

-- Titlebars come from collar, loaded on every config load.
-- The plugin reloads the config once it is in, which is the pass that finds its
-- options here. Its options reset on every load, so it draws nothing until enabled.
--
-- The plugin draws a bar only on a floating window with its tag, and every
-- window carries the tag, so tiling a window takes its titlebar away and
-- floating it brings it back.
local function titlebars_installed()
  local file = io.open(TITLEBARS, "r")
  if not file then
    return false
  end
  file:close()
  return true
end

local function titlebars()
  if not titlebars_installed() then
    return
  end

  hl.plugin.load(TITLEBARS)

  if not hl.plugin.hyprbars then
    return
  end

  local colors = theme_colors()
  local window = [[window = "address:%WINDOW%"]]
  -- During an upgrade the loaded plugin can predate these options.
  local has_app_icon = hl.get_config("plugin.hyprbars.bar_app_icon") ~= nil
  local has_endless_tag = hl.get_config("plugin.hyprbars.endless_tag") ~= nil
  local has_cards = hl.get_config("plugin.hyprbars.card_tag") ~= nil
  local has_count = hl.get_config("plugin.hyprbars.more_tag") ~= nil

  hl.config({
    plugin = {
      hyprbars = {
        enabled = true,
        workspace_tag = TITLEBAR_TAG,
        bar_height = TITLEBAR_HEIGHT,
        bar_color = colors.titlebar,
        col = { text = colors.foreground },
        bar_text_font = "monospace",
        bar_text_size = 12,
        bar_text_weight = "normal",
        bar_text_align = "left",
        bar_title_enabled = not has_app_icon,
        bar_app_icon = has_app_icon or nil,
        endless_tag = has_endless_tag and CANVAS_TAG or nil,
        card_tag = has_cards and "reynard-deck-behind" or nil,
        more_tag = has_count and "reynard-deck-last" or nil,
        covered_tag = has_count and "reynard-deck-covered" or nil,
        tab_tag = hl.get_config("plugin.hyprbars.tab_tag") ~= nil and "reynard-tab" or nil,
        on_more_click = has_count and "hyprctl eval 'o.scatter.open()'" or nil,
        bar_buttons_alignment = "right",
        bar_part_of_window = true,
        bar_precedence_over_border = true,
        bar_padding = 10,
        bar_button_padding = 8,
        button_rounding = 0,
        icon_on_hover = false,
        on_double_click = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'",
      },
    },
  })

  hl.window_rule({ match = { class = ".*" }, tag = "+" .. TITLEBAR_TAG })

  -- A titlebar over an app's own frame would be a second header, and overlays
  -- meant to sit on top of everything else stay bare. A Chromium browser drops
  -- its frame when set to use the system title bar, and asks the compositor
  -- for one instead, so its titlebar follows what it asks for: the tab strip
  -- alone gives only its empty end to drag the window by.
  hl.window_rule({ match = { class = o.self_framed_apps }, ["hyprbars:no_bar"] = true })
  hl.window_rule({ match = { class = o.self_framed_apps }, ["hyprbars:no_bar"] = "csd" })
  hl.window_rule({ match = { tag = "pip" }, ["hyprbars:no_bar"] = true })
  hl.window_rule({ match = { class = "^WebcamOverlay-(small|medium|large)$" }, ["hyprbars:no_bar"] = true })
  hl.window_rule({ match = { class = "^(Hermes|com\\.nousresearch\\.hermes)$", title = "^Hermes HUD$" }, ["hyprbars:no_bar"] = true })

  -- The titlebars draw each shape themselves, in one frame with one stroke. The
  -- icon is the text a plugin from before the shapes shows in its place. A
  -- button has no face of its own: one in the bar's color is a second layer of
  -- it, which shows as a box wherever the window isn't fully opaque.
  for _, button in ipairs({
    { icon = "×", shape = "close", action = "hyprctl dispatch 'hl.dsp.window.close({ " .. window .. " })'" },
    { icon = "□", shape = "maximize", action = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'" },
    -- Minimized windows wait in the dock, which brings them back.
    { icon = "−", shape = "minimize", action = "reynard-hyprland-window-minimize %WINDOW%" },
  }) do
    hl.plugin.hyprbars.add_button({
      bg_color = "rgba(00000000)",
      fg_color = colors.foreground,
      size = 20,
      icon = button.icon,
      shape = button.shape,
      action = button.action,
    })
  end
end

-- Runs once every saved mode has loaded. A reload is a fresh start on this side
-- but not for the windows, so each one is brought in line with the modes as they
-- now stand: moving the default away from floating has to give back what it
-- floated, even though nothing names those workspaces any more.
function M.apply()
  tiling.apply()
  for _, id in ipairs(tiling.owners()) do
    if not modes[id] then
      sync_tiling(id)
    end
  end

  -- A default that no longer floats can leave no saved mode at all to start the
  -- watchers, while the windows it floated still carry its tags.
  local leftovers = #hl.get_windows({ tag = FLOATED_TAG }) > 0 or #hl.get_windows({ tag = WORKSPACE_TAG }) > 0

  if anything_floats() or leftovers then
    watch()
  end

  if watching then
    arrange(hl.get_windows())
  end

  if anything_floats() then
    set_up_floating()
  end

  titlebars()
end

-- What floating workspaces need on top of the rest of the config: shadows and
-- opaque windows. Run while the config loads when something floats already,
-- and otherwise the moment a workspace starts floating, so Super + L brings
-- them without reloading Hyprland.
set_up_floating = function()
  if floating_ready then
    return
  end
  floating_ready = true

  -- Overlapping windows need depth to tell apart, and a translucent window over
  -- another is hard to read.
  if not hl.get_config("decoration.shadow.enabled") then
    hl.config({ decoration = { shadow = { enabled = true, range = 16, render_power = 3, color = "rgba(00000035)" } } })
    o.window(".*", { no_shadow = true })
    o.window({ tag = WORKSPACE_TAG }, { no_shadow = false })
  end

  -- Glassy windows are see-through everywhere, floating workspaces included.
  if o.window_mode ~= "glassy" then
    o.window(o.tagged(WORKSPACE_TAG), { opacity = "1.0 override 1.0 override" })
  end
  if o.scatter then
    o.scatter.rules_changed()
  end
end

return M
