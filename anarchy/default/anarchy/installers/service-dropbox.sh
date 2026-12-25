#!/bin/bash
set -euo pipefail

app_id="com.dropbox.Client"
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/flatpak-common.sh"

# The Flatpak carries Dropbox's own command line tool, but not on the PATH. The
# panel, Stash and the terminal all run it as dropbox-cli.
cli="$HOME/.local/bin/dropbox-cli"

write_cli() {
  mkdir -p "${cli%/*}"
  cat >"$cli" <<'EOF'
#!/bin/bash
# Dropbox's command line tool, from its Flatpak. Written by Anarchy.
app=com.dropbox.Client
if [[ ${1:-} == "start" ]]; then
  # The Flatpak stays in the foreground, and opens the sign-in page itself.
  setsid uwsm-app -- flatpak run "$app" start >/dev/null 2>&1 &
  for ((i = 0; i < 50; i++)); do
    # running exits with 1 when Dropbox is.
    flatpak run "$app" running >/dev/null 2>&1
    (($? == 1)) && exit 0
    sleep 0.2
  done
  echo "Dropbox didn't start." >&2
  exit 1
fi
exec flatpak run "$app" "$@"
EOF
  chmod +x "$cli"
}

case "${1:-}" in
detect)
  flatpak_installed "$app_id"
  ;;
install)
  echo "Installing Dropbox..."
  flatpak_install "$app_id"
  write_cli
  echo "Adding Dropbox to the bar..."
  anarchy-plugin-enable anarchy.dropbox
  echo "Starting Dropbox..."
  "$cli" start
  anarchy-install-note "Click the Dropbox icon in the bar to set it up"
  ;;
update)
  flatpak_update "$app_id"
  ;;
remove)
  echo "Removing Dropbox..."
  anarchy-plugin-disable anarchy.dropbox || true
  flatpak_remove "$app_id"
  rm -f "$cli"
  echo ""
  echo "Dropbox has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
