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
