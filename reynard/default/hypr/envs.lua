local paths = require("default.hypr.paths")
local require_optional = require("default.hypr.require_optional")

-- Gum styling in ANSI palette colors, so it follows the terminal's theme.
require("default.hypr.gum")

-- Cursor size.
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- Restore the chosen cursor theme before clients inherit the session environment.
local cursor_file = io.open(paths.home .. "/.local/state/reynard/current/cursors.theme", "r")
if cursor_file then
  local theme = cursor_file:read("*l") or ""
  cursor_file:close()
  if #theme <= 100 and theme:match("^%w[%w%._%+%-]*$") then
    -- A Hyprland that began without this config, as in safe mode after a crash,
    -- has picked another cursor by now.
    if os.getenv("HYPRCURSOR_THEME") ~= theme then
      hl.exec_cmd("hyprctl setcursor " .. theme .. " 24")
    end
    hl.env("XCURSOR_THEME", theme)
    hl.env("HYPRCURSOR_THEME", theme)
  end
end

-- Force all apps to use Wayland.
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qtengine")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("OZONE_PLATFORM", "wayland")
hl.env("XDG_SESSION_TYPE", "wayland")

-- Allow better support for screen sharing (Google Meet, Discord, etc).
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Keep an explicitly chosen Compose file. Otherwise prefer personal entries
-- and use the image's definitions until the user creates their own file.
local user_compose = paths.config_home .. "/XCompose"
local default_compose = paths.reynard_path .. "/default/xcompose"
local compose = os.getenv("XCOMPOSEFILE")
if not compose or compose == "" or compose == default_compose or compose == user_compose then
  local file = io.open(user_compose, "r")
  compose = file and user_compose or default_compose
  if file then file:close() end
end
hl.env("XCOMPOSEFILE", compose)

-- hyprctl setenv doesn't reach keybind dispatcher env; use hl.env.
hl.env("REYNARD_PATH", paths.reynard_path)

local bin_dir = paths.reynard_path .. "/bin"
local kept = {}
for entry in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
  if entry ~= bin_dir then table.insert(kept, entry) end
end
table.insert(kept, 1, bin_dir)
hl.env("PATH", table.concat(kept, ":"))

-- Hardware-specific environment (present only in *-nvidia images).
require_optional.module("default.hypr.nvidia")

hl.config({
  xwayland = {
    force_zero_scaling = true,
  },

  ecosystem = {
    no_update_news = true,
    no_donation_nag = true,
  },
})
