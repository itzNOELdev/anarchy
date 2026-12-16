# Shared readiness checks for tests that log in through greetd.

greeter_visible() {
  root_vm bash -ec '
    systemctl is-active --quiet greetd
    runtime=/run/user/$(id -u greetd)
    runuser -u greetd -- env XDG_RUNTIME_DIR="$runtime" hyprctl -i 0 layers -j |
      jq -e '\''any(.[] | .levels[][]; .namespace == "anarchy-splash" and .alpha == 1)'\'' >/dev/null
  ' 2>/dev/null
}

shell_ready() {
  session_vm anarchy-shell shell ping >/dev/null 2>&1
}

# Scenarios share one VM, and each that logs in starts at the login screen, so
# it logs out again before it ends. The session scenario runs first: it checks
# accounts no other scenario has used yet, and leaves the VM at the login
# screen after its autologin reboot.
log_out() {
  session_vm uwsm stop >/dev/null 2>&1 || true
  wait_for 40 greeter_visible
}
