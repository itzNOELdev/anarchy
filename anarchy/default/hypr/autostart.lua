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
  -- Start the shell first so it brings up the desktop without competing with
  -- session helpers.
  hl.exec_cmd("anarchy-launch-shell")
  -- Slow app launch fix -- set systemd and D-Bus activation vars before
  -- starting session services.
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")

  local home = os.getenv("HOME")
  hl.exec_cmd("anarchy-theme-ensure --notify")
  if not home or not regular_file_exists(home .. "/.local/state/anarchy/done/first-run-user") then
    hl.exec_cmd("anarchy-provision-first-run")
  end

  if home and regular_file_exists(home .. "/.local/state/anarchy/current/cursors.name") then
    hl.exec_cmd("anarchy-theme-set-cursors")
  end

  hl.exec_cmd("anarchy-hyprland-software-rendering")
  hl.exec_cmd(o.launch("anarchy-hyprland-monitor-watch"))
  if
    regular_file_exists("/sys/class/leds/asus::camera/brightness")
    or regular_file_exists("/sys/class/leds/platform::camera/brightness")
  then
    hl.exec_cmd("anarchy-camera-privacy sync")
  end

  -- Queued next-boot repairs must land before the user opens affected apps; with nothing queued this returns
  -- immediately. Defer background daemons and browser prewarm so anarchy-shell
  -- brings up the desktop without competing for CPU and I/O, and prewarm still
  -- starts after next-boot.
  hl.exec_cmd("sleep 1.5 && anarchy-powerprofiles-init")
  hl.exec_cmd("anarchy-provision-next-boot; sleep 2 && systemctl --user start anarchy-browser-prewarm.service")
  -- Encrypted drives unlock with their keyfile or ask for their password in the shell (anarchy-drive-unlock).
  hl.exec_cmd("sleep 2 && " .. o.launch("anarchy-drive-automount"))

  -- Run post-boot hooks after startup config has loaded.
  hl.exec_cmd("sleep 2 && " .. o.launch("anarchy-hook post-boot"))
end)
