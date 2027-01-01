#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# Steam installs and Steam's removal on platform fixtures.

require_platform_fixtures "app-install hooks on platform fixtures"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fake_platform "$tmp/x86" x86

stub_bin=$tmp/bin
reynard_path=$tmp/reynard
mkdir -p "$stub_bin" "$reynard_path/default/helpers" "$reynard_path/config"
for command in reynard-pkg-add reynard-pkg-aur-add reynard-pkg-drop; do
  printf '#!/bin/bash\nprintf "%%s %%s\\n" "%s" "$*" >>"%s"\n' "$command" "$tmp/calls" >"$stub_bin/$command"
done
# Nothing is installed yet when asked, so an install isn't skipped.
printf '#!/bin/bash\n[[ $1 == "info" ]] && exit 1\nprintf "flatpak %%s\\n" "$*" >>"%s"\n' "$tmp/calls" >"$stub_bin/flatpak"
for command in setsid; do
  printf '#!/bin/bash\nexit 0\n' >"$stub_bin/$command"
done
printf '#!/bin/bash\n[[ -n ${STEAM_RUNNING:-} ]]\n' >"$stub_bin/pgrep"
cat >"$stub_bin/pkill" <<SH
#!/bin/bash
printf 'pkill %s\n' "\$*" >>"$tmp/calls"
if [[ -n \${STEAM_STOP_FILE:-} ]]; then
  rm -f "\$STEAM_STOP_FILE"
fi
SH
# Someone who isn't an administrator, whoever runs this: an administrator's apps
# are installed for everyone.
printf '#!/bin/bash\n[[ $* == *n* ]] && echo alice || exec /usr/bin/id "$@"\n' >"$stub_bin/id"
chmod +x "$stub_bin"/*

run() {
  local platform=$1
  shift
  rm -f "$tmp/calls" "$tmp/flags-at-hook"
  rm -rf "$tmp/home"
  mkdir -p "$tmp/home"
  HOME="$tmp/home" REYNARD_PATH="$reynard_path" REYNARD_OPT_PATH="$tmp/opt" \
    REYNARD_SOFTWARE_CATALOG="$ROOT/default/reynard/software.json" \
    REYNARD_SOFTWARE_INSTALLERS_DIR="$ROOT/default/reynard/installers" \
    REYNARD_PROC_ROOT="$tmp/$platform/proc" \
    PATH="$stub_bin:$tmp/$platform/bin:$ROOT/bin:$PATH" bash "$@" >"$tmp/output" 2>&1
}

# ── Steam ────────────────────────────────────────────────────────────────────

run x86 "$ROOT/bin/reynard-software" install steam || fail "x86: Steam installs" "$(cat "$tmp/output")"
[[ $(cat "$tmp/calls") == "flatpak install --user -y flathub com.valvesoftware.Steam" ]] ||
  fail "x86: Steam installs via Flatpak" "$(cat "$tmp/calls")"
run x86 "$ROOT/bin/reynard-software" remove steam || fail "x86: Steam is removed" "$(cat "$tmp/output")"
[[ $(head -n 1 "$tmp/calls") == "flatpak uninstall --user -y com.valvesoftware.Steam" ]] ||
  fail "x86: Steam is removed via Flatpak" "$(cat "$tmp/calls")"

# Running Steam is quit before dropping the Flatpak app and removing its data.
touch "$tmp/steam-running"
printf '#!/bin/bash\n[[ -e %s ]]\n' "$tmp/steam-running" >"$stub_bin/pgrep"
STEAM_STOP_FILE="$tmp/steam-running" run x86 "$ROOT/bin/reynard-software" remove steam ||
  fail "x86: running Steam is stopped and removed" "$(cat "$tmp/output")"
[[ $(head -n 2 "$tmp/calls") == $'pkill -u '"$(id -u)"$' -x steam|steamwebhelper\nflatpak uninstall --user -y com.valvesoftware.Steam' ]] ||
  fail "x86: Steam is stopped before uninstalling" "$(cat "$tmp/calls")"
printf '#!/bin/bash\n[[ -n ${STEAM_RUNNING:-} ]]\n' >"$stub_bin/pgrep"

pass "x86: Steam installs and is removed via Flatpak, stopping a running client first"

run x86 -c '
  export XDG_DATA_HOME="$HOME/custom-data" XDG_CONFIG_HOME="$HOME/custom-config" XDG_CACHE_HOME="$HOME/custom-cache"
  mkdir -p "$HOME/.local/share/Steam" "$HOME/.config/steam" "$HOME/.cache/steam" "$HOME/.var/app/com.valvesoftware.Steam" \
    "$XDG_DATA_HOME/Steam" "$XDG_CONFIG_HOME/steam" "$XDG_CACHE_HOME/steam"
  "$1" remove steam && [[ -e $XDG_DATA_HOME/Steam && -e $HOME/.var/app/com.valvesoftware.Steam ]] && exec "$1" delete-data steam
' _ "$ROOT/bin/reynard-software" || fail "x86: removing Steam keeps its data until that is deleted" "$(cat "$tmp/output")"
for steam_dir in .local/share/Steam .config/steam .cache/steam .var/app/com.valvesoftware.Steam custom-data/Steam custom-config/steam custom-cache/steam; do
  [[ ! -e $tmp/home/$steam_dir ]] || fail "x86: Steam data is deleted from $steam_dir"
done
pass "x86: Steam keeps its data until asked, then deletes it from default and custom XDG directories"
