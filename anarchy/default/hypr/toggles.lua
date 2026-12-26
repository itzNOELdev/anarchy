local paths = require("default.hypr.paths")
local require_all = require("default.hypr.require_all")

local toggles_dir = paths.state_home .. "/anarchy/toggles/hypr"
package.path = toggles_dir .. "/?.lua;" .. package.path

-- touchpad-disabled.lua / touchscreen-disabled.lua were generated Lua in older
-- versions and could carry an injected USB device name. Exclude them so a
-- leftover file on disk cannot execute on reload; disabled-input-device reads
-- the plain state files instead.
--
-- A file named as one of Anarchy's own toggles only says that it is on: the
-- toggle itself loads from the image, so an update to it reaches everyone.
require_all.files(toggles_dir, nil, {
  reload = true,
  shipped = paths.anarchy_path .. "/default/hypr/toggles",
  exclude = {
    ["touchpad-disabled"] = true,
    ["touchscreen-disabled"] = true,
  },
})

local disabled_input_device = require("default.hypr.disabled-input-device")
disabled_input_device("touchpad")
disabled_input_device("touchscreen")

require("default.hypr.workspace-layouts")

-- After hypr/monitors.lua, so each monitor's mode, position and scale as
-- chosen in the display panel win over a rule written there.
require("default.hypr.monitor-settings")
