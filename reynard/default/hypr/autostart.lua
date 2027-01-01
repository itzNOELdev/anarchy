local function regular_file_exists(path)
  local file = io.open(path, "r")
  if not file then
    return false
  end
  local ok = file:read(0) ~= nil
  file:close()
  return ok
end

hl.on("hyprland.start", function()
  -- The startup cover waits for the apps of the last session, if there are any.
  require("default.hypr.reopen").login()
  -- Start the shell first so it brings up the desktop without competing with
  -- session helpers.
  hl.exec_cmd("reynard-launch-shell")
  -- Slow app launch fix -- set systemd and D-Bus activation vars before
  -- starting session services.
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")

  local home = os.getenv("HOME")
  hl.exec_cmd("reynard-theme-ensure --notify")
  if not home or not regular_file_exists(home .. "/.local/state/reynard/done/first-run-user") then
    hl.exec_cmd("reynard-provision-first-run")
  end

  if home and regular_file_exists(home .. "/.local/state/reynard/current/cursors.name") then
    hl.exec_cmd("reynard-theme-set-cursors")
  end

  -- hyprsunset keeps the night light's schedule, and has nothing to do without one.
  if require("default.hypr.shell-toml")("nightlight", { schedule = { ["true"] = true, ["false"] = true } }).schedule == "true" then
    hl.exec_cmd("reynard-nightlight start")
  end

  hl.exec_cmd("reynard-hyprland-software-rendering")
  hl.exec_cmd(o.launch("reynard-hyprland-monitor-watch"))
  if
    regular_file_exists("/sys/class/leds/asus::camera/brightness")
    or regular_file_exists("/sys/class/leds/platform::camera/brightness")
  then
    hl.exec_cmd("reynard-camera-privacy sync")
  end

  -- Queued next-boot repairs must land before the user opens affected apps; with nothing queued this returns
  -- immediately. Background daemons wait so reynard-shell brings up the desktop
  -- without competing for CPU and I/O.
  hl.exec_cmd("sleep 1.5 && reynard-powerprofiles-init")
  hl.exec_cmd("reynard-provision-next-boot")
  -- Encrypted drives unlock with their keyfile or ask for their password in the shell (reynard-drive-unlock).
  hl.exec_cmd("sleep 2 && " .. o.launch("reynard-drive-automount"))

  -- Run post-boot hooks after startup config has loaded.
  hl.exec_cmd("sleep 2 && " .. o.launch("reynard-hook post-boot"))
end)
