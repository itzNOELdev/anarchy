-- Shared helpers for Hyprland Lua configuration.

local paths = require("default.hypr.paths")

o = o or {}

local function shell_quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

o.shell_quote = shell_quote

-- Chromium-based browsers. Rule classes match the whole name, so their web apps
-- (chrome-<host>_<path>-<profile>) aren't included.
o.chromium_browsers = "((google-)?[cC]hrom(e|ium)|org\\.chromium\\.Chromium|com\\.google\\.Chrome|[bB]rave-(browser|origin)|[mM]icrosoft-edge|Vivaldi-stable|helium)"
o.chromium_browsers_except_helium = "((google-)?[cC]hrom(e|ium)|org\\.chromium\\.Chromium|com\\.google\\.Chrome|[bB]rave-(browser|origin)|[mM]icrosoft-edge|Vivaldi-stable)"

-- Apps that draw their own header with a close button: those browsers, Helium excepted below.
-- Floating workspaces give them no titlebar, except a browser set to use the
-- system title bar, which then has no frame of its own. Web apps keep theirs,
-- having no tab strip to drag the window by. GTK apps with a header bar are not
-- here: Anarchy's empty GTK button layout leaves them no close button, so they
-- take the titlebar like any other window.
--
-- Helium is excluded: Anarchy updates atomically and never edits a browser
-- profile to the system title bar, so Helium never asks the compositor to
-- decorate it and would be left with no bar at all. It takes the titlebar
-- like any other window.
--
-- Their maximize requests stay suppressed: Hyprland reports every app as
-- maximized and takes any maximize request as a toggle, so Chrome's request to
-- return to "maximized" after leaving fullscreen would maximize a normal window.
o.self_framed_apps = o.chromium_browsers_except_helium

local function file_exists(path)
  local file = io.open(path, "r")
  if file then
    file:close()
    return true
  end

  return false
end

-- Hyprland reaps its own children, so os.execute() can't retrieve an exit status
-- from inside the compositor. Read a marker off stdout instead.
function o.shell_succeeds(command)
  -- Subshell, so the redirection covers every command rather than binding to
  -- the last one and letting an earlier one write its own OK into the pipe.
  local pipe = io.popen("( " .. command .. " ) >/dev/null 2>&1 && echo OK")
  if not pipe then
    return false
  end

  local output = pipe:read("*a") or ""
  pipe:close()

  return output:find("OK", 1, true) ~= nil
end

function o.cmd_present(command)
  if command:find("/", 1, true) then
    return file_exists(command)
  end

  local path = os.getenv("PATH") or "/usr/local/bin:/usr/bin"
  for directory in (path .. ":"):gmatch("([^:]*):") do
    if file_exists((directory ~= "" and directory or ".") .. "/" .. command) then
      return true
    end
  end

  return false
end

function o.cmd_missing(command)
  return not o.cmd_present(command)
end

-- The global shortcuts the shell registers, read from the same list it reads.
local shell_shortcuts = nil

local function shell_shortcut_registered(name)
  if not shell_shortcuts then
    shell_shortcuts = {}
    local file = io.open(paths.anarchy_path .. "/default/anarchy/shortcuts", "r")
    if file then
      for line in file:lines() do
        local kind, target = line:match("^(%a+)%s+(%S+)%s*$")
        if kind then
          shell_shortcuts[kind .. "." .. target] = true
        end
      end
      file:close()
    end
  end

  return shell_shortcuts[name] == true
end

o.shell_shortcuts = true

-- Reach the shell through its global shortcut when it registers one, so the
-- keypress spawns nothing. Anything else runs the command as before.
local function shell_dispatcher(kind, target, command)
  local name = kind .. "." .. target
  if o.shell_shortcuts and shell_shortcut_registered(name) then
    return hl.dsp.global("anarchy:" .. name)
  end

  return command
end

local function command_from(value, description)
  if type(value) ~= "table" then
    return value
  end

  if value.anarchy then
    return "anarchy-launch-" .. value.anarchy
  elseif value.menu then
    return shell_dispatcher("menu", value.menu, "anarchy-menu toggle " .. shell_quote(value.menu))
  elseif value.panel then
    return shell_dispatcher("panel", value.panel, "anarchy-shell shell toggle " .. shell_quote(value.panel))
  elseif value.audio then
    return shell_dispatcher("audio", value.audio, "anarchy-audio-output-volume " .. shell_quote(value.audio))
  elseif value.brightness then
    local step = value.brightness == "raise" and "+5%" or "5%-"
    return shell_dispatcher("brightness", value.brightness, "anarchy-brightness-display " .. step)
  elseif value.ipc then
    local target, method = value.ipc:match("^(.+)%.([^.]+)$")
    return shell_dispatcher("ipc", value.ipc, "anarchy-shell " .. shell_quote(target) .. " " .. shell_quote(method))
  elseif value.panel_at then
    local section, index = value.panel_at:match("^([^:]+):(.+)$")
    return shell_dispatcher("panelAt", value.panel_at, "anarchy-shell -q shell togglePanelAt " .. shell_quote(section or "right") .. " " .. shell_quote(index or value.panel_at))
  elseif value.focus and value.launch then
    return o.launch_sole(value.focus, value.launch)
  elseif value.launch then
    return o.launch(value.launch)
  elseif value.webapp then
    if value.focus then
      return o.launch_webapp_sole(description, value.webapp)
    else
      return o.launch_webapp(value.webapp)
    end
  elseif value.tui then
    if value.focus then
      return "anarchy-launch-or-focus-tui " .. shell_quote(value.tui)
    else
      return "anarchy-launch-tui " .. shell_quote(value.tui)
    end
  end

  return value
end

local function run_dispatcher(dispatcher)
  if type(dispatcher) == "string" then
    hl.exec_cmd(dispatcher)
  elseif type(dispatcher) == "function" then
    dispatcher()
  else
    hl.dispatch(dispatcher)
  end
end

function o.bind(keys, description, dispatcher, options)
  local opts = options or {}

  if description then
    opts.description = description
  end

  dispatcher = command_from(dispatcher, description)

  if type(dispatcher) == "string" then
    dispatcher = hl.dsp.exec_cmd(dispatcher)
  end

  hl.bind(keys, dispatcher, opts)
end

function o.rebind(keys, description, dispatcher, options)
  hl.unbind(keys)
  o.bind(keys, description, dispatcher, options)
end

-- Hyprland resolves keybinds for every keyboard before it merges keys pressed
-- on several devices at once. Laptops with two ACPI power buttons therefore
-- run a power-key bind twice for one press, which toggles the menu open and
-- straight back shut. Key events arrive with a timestamp just before the bind
-- runs, so a second press in the same burst can be ignored without waiting.
local last_key_time
if hl.on then
  hl.on("input.keyboard.key", function(_, time)
    if type(time) == "number" then
      last_key_time = time
    end
  end)
end

function o.bind_coalesced(keys, description, dispatcher, options)
  local action = command_from(dispatcher, description)
  local last_press

  local function on_press()
    local now = last_key_time
    if now and last_press and now - last_press < 100 then
      return
    end

    last_press = now
    run_dispatcher(action)
  end

  if type(action) == "string" then
    o.bind_commands[on_press] = action
  end
  o.bind_dispatchers[on_press] = action
  o.bind(keys, description, on_press, options)
end

-- Bind one action to a tap of a key and another to two quick ones. A single tap
-- waits just long enough to see that no second press follows it, so the first
-- action never flashes by on the way to the second.
function o.bind_taps(keys, description, once, twice, options)
  once, twice = command_from(once, description), command_from(twice, description)
  local waiting, second

  local function on_press()
    second, waiting = waiting ~= nil, nil
  end

  local function on_release()
    if second then
      second = false
      run_dispatcher(twice)
      return
    end

    local tap = {}
    waiting = tap
    hl.timer(function()
      if waiting == tap then
        waiting = nil
        run_dispatcher(once)
      end
    end, { type = "oneshot", timeout = 150 })
  end

  if type(once) == "string" then
    o.bind_commands[on_release] = once
  end
  o.bind_dispatchers[on_release] = once

  local release_options = { release = true }
  for key, value in pairs(options or {}) do
    release_options[key] = value
  end
  o.bind(keys, nil, on_press, options)
  o.bind(keys, description, on_release, release_options)
end

function o.launch(command)
  return "uwsm-app -- " .. command
end

-- The command each function bind stands for, so the keybindings menu can still
-- run a bind that Hyprland only reports as Lua.
o.bind_commands = {}

-- The Lua expression each function bind stands for, for binds with no command
-- to run instead. The menu dispatches it as `hyprctl dispatch <expression>`.
o.bind_expressions = {}

-- The original dispatcher behind a wrapped function bind, so config readers
-- keep seeing what the bind does rather than an opaque Lua callback.
o.bind_dispatchers = {}

-- Hand the launcher the focused window's pid, which it would otherwise ask
-- Hyprland for, to open the new terminal in that terminal's directory.
function o.launch_terminal()
  local function launch()
    local window = hl.get_active_window()
    if window and window.pid then
      hl.exec_cmd("anarchy-launch-terminal --pid=" .. window.pid)
    else
      hl.exec_cmd("anarchy-launch-terminal")
    end
  end

  o.bind_commands[launch] = "anarchy-launch-terminal"
  return launch
end

function o.exec_on_start(command)
  hl.on("hyprland.start", function()
    hl.exec_cmd(command)
  end)
end

function o.launch_on_start(command)
  o.exec_on_start(o.launch(command))
end

function o.launch_webapp(url)
  return "anarchy-launch-webapp " .. shell_quote(url)
end

function o.launch_webapp_sole(name, url)
  return "anarchy-launch-or-focus-webapp " .. shell_quote(name) .. " " .. shell_quote(url)
end

function o.launch_sole(match, command)
  return "anarchy-launch-or-focus " .. shell_quote(match) .. " " .. shell_quote(o.launch(command))
end

function o.bind_toggle(keys, description, toggle, options)
  o.bind(keys, description, "anarchy-toggle-" .. toggle, options)
end

-- Hyprland starts a fresh Lua state on every reload, so a hold binding would
-- forget a press made before the reload and skip its release: a chord with the
-- hold key that reloads the config, like Super + Ctrl + Right Alt + Delete for
-- mirroring, left dictation recording until its time limit. A file in this
-- Hyprland instance's runtime directory marks the hold, and the reload ends it.
local function hold_marker(keys)
  local runtime = os.getenv("XDG_RUNTIME_DIR")
  local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if not runtime or runtime == "" or not signature or signature == "" then
    return nil
  end

  return runtime .. "/hypr/" .. signature .. "/anarchy-held-" .. keys:gsub("[^%w]", "_")
end

-- Bind one action to a key's press and another to its release, as for
-- push-to-talk. Hyprland skips a plain release bind once another key or mouse
-- button is released during the hold, or once the modifiers have changed, so
-- typing while holding the key would never run the release. The release half
-- here is transparent and ignores modifiers, and runs only after its own press
-- did, so letting go of the key without the rest of the chord does nothing. It
-- is also non-consuming: a release bind that ignores modifiers would otherwise
-- take the key from apps whenever it is pressed with other modifiers, such as
-- Shift+F9, or without them, such as a plain x for SUPER + X.
function o.bind_hold(keys, press_description, press, release_description, release, options)
  local held = false
  local marker = hold_marker(keys)
  press, release = command_from(press, press_description), command_from(release, release_description)

  local function run(dispatcher)
    run_dispatcher(dispatcher)
  end

  if marker and os.remove(marker) then
    run(release)
  end

  local function on_press()
    held = true
    if marker then
      local file = io.open(marker, "w")
      if file then
        file:close()
      end
    end
    run(press)
  end

  local function on_release()
    if held then
      held = false
      if marker then
        os.remove(marker)
      end
      run(release)
    end
  end

  if type(press) == "string" then
    o.bind_commands[on_press] = press
  end
  if type(release) == "string" then
    o.bind_commands[on_release] = release
  end
  o.bind_dispatchers[on_press] = press
  o.bind_dispatchers[on_release] = release

  local press_options, release_options = {}, {}
  for key, value in pairs(options or {}) do
    press_options[key], release_options[key] = value, value
  end
  -- Options that change when the press half fires would break the release half.
  for _, key in ipairs({ "repeating", "long_press", "click", "drag" }) do
    release_options[key] = nil
  end
  release_options.release, release_options.transparent = true, true
  release_options.ignore_mods, release_options.non_consuming = true, true

  o.bind(keys, press_description, on_press, press_options)
  o.bind(keys, release_description, on_release, release_options)
end

function o.notify(message)
  return "anarchy-notification-send -u low " .. shell_quote(message)
end

-- Whether this session gets default/hypr/software-rendering.lua's lighter look:
-- it renders on the CPU (llvmpipe or softpipe), as
-- anarchy-hyprland-software-rendering marks it once Hyprland is up, and the user
-- hasn't turned `what` ("animations" or "blur") back on there with
-- anarchy-toggle-animations or anarchy-toggle-blur. Shadows go with animations.
function o.software_rendering_defaults(what)
  local runtime = os.getenv("XDG_RUNTIME_DIR")
  local signature = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if not runtime or runtime == "" or not signature or signature == "" then
    return false
  end

  return file_exists(runtime .. "/hypr/" .. signature .. "/anarchy-software-rendering")
    and not file_exists(paths.home .. "/.local/state/anarchy/toggles/" .. what .. "-without-gpu")
end

-- What makes apps float on their own account, so a floating workspace can
-- leave their floating to them: the class and title patterns of rules that
-- float them, the tags rules float, and the patterns of rules that tag them.
o.floating_apps = { class = {}, title = {}, tags = {}, tagged = {} }
-- Helpers reload before workspace modes, so discard the previous config's hook.
o.floating_apps_changed = nil

-- How see-through windows are (anarchy-hyprland-window-transparency), and the
-- opacity Opaque or Glassy gives every window; nil in Transparent, where each
-- rule keeps its own. It overrides decoration.active_opacity, which would
-- otherwise multiply with it.
local toggles_dir = paths.state_home .. "/anarchy/toggles/hypr"
o.window_mode = file_exists(toggles_dir .. "/window-opaque.lua") and "opaque"
  or file_exists(toggles_dir .. "/window-glassy.lua") and "glassy"
  or "transparent"
local opacity = require("default.hypr.shell-toml")("opacity", { glassy = { 20, 100 }, active = { 20, 100 }, inactive = { 20, 100 } })
local function share(percent)
  return string.format("%.4g", (percent or 100) / 100)
end
local glassy = share(opacity.glassy) .. " override"
o.mode_opacity = ({ opaque = "1 override 1 override", glassy = glassy .. " " .. glassy })[o.window_mode]
local transparent_opacity = share(opacity.active) .. " " .. share(opacity.inactive)

function o.window(match, rules)
  local floating_changed = false
  rules.match = rules.match or {}

  -- A rule at the end can't settle this alone. When a window's tags change,
  -- Hyprland applies again only the rules that match tags, so an earlier one
  -- would bring its own opacity back and turn an opaque window see-through.
  if rules.opacity and o.mode_opacity then
    rules.opacity = o.mode_opacity
  end

  if type(match) == "string" then
    rules.match.class = match
  else
    for key, value in pairs(match) do
      rules.match[key] = value
    end
  end

  if rules.float == true then
    -- Only a rule floating a tag alone floats everything with that tag; one
    -- that also names a class or title floats just those, recorded below.
    if type(rules.match.tag) == "string" and rules.match.class == nil and rules.match.title == nil then
      o.floating_apps.tags[rules.match.tag] = true
      floating_changed = true
    end
    for _, key in ipairs({ "class", "title" }) do
      if type(rules.match[key]) == "string" then
        table.insert(o.floating_apps[key], rules.match[key])
        floating_changed = true
      end
    end
  end

  if type(rules.tag) == "string" and rules.tag:sub(1, 1) == "+" then
    local tag = rules.tag:sub(2)
    o.floating_apps.tagged[tag] = o.floating_apps.tagged[tag] or {}
    for _, key in ipairs({ "class", "title" }) do
      if type(rules.match[key]) == "string" then
        table.insert(o.floating_apps.tagged[tag], { key = key, pattern = rules.match[key] })
        floating_changed = true
      end
    end
  end

  hl.window_rule(rules)
  if floating_changed and o.floating_apps_changed then
    o.floating_apps_changed()
  end
end

-- Opt a window in to Anarchy's standard active/inactive transparency. The tag
-- lets Appearance > Windows > Window Opacity turn these windows opaque or glassy.
function o.transparent_window(match, opacity)
  o.window(match, { opacity = opacity or transparent_opacity, tag = "+transparent-window" })
end

-- Draw terminals solid even when their own config makes the background
-- see-through, so Opaque means opaque and Glassy doesn't fade them twice. The
-- rule fills in the rounded corners of an app's menus too, which these don't
-- have; Ghostty does, so anarchy-theme-set-glass sets it in its config instead.
-- Anarchy's own terminal windows, whose app-ids don't say which terminal they
-- are, count while the default is one of the others.
function o.solid_terminals()
  local classes = "Alacritty|kitty|foot|org\\.codeberg\\.dnkl\\.foot"
  local list = io.open(paths.config_home .. "/xdg-terminals.list", "r")
  if list then
    for line in list:lines() do
      local id = line:match("^%s*([^#%s]%S*)")
      if id then
        if id == "kitty.desktop" or id == "foot.desktop" then
          classes = classes .. "|org\\.anarchy\\..*|TUI\\..*"
        end
        break
      end
    end
    list:close()
  end
  o.window("(" .. classes .. ")", { force_rgbx = true })
end

-- Dynamic tags carry their name; rule-applied tags carry a trailing "*".
function o.has_tag(window, name)
  for _, tag in ipairs(window.tags or {}) do
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end
