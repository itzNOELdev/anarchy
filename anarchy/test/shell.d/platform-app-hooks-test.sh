#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# Steam installs and Steam's removal on platform fixtures.

require_platform_fixtures "app-install hooks on platform fixtures"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

fake_platform "$tmp/x86" x86

stub_bin=$tmp/bin
anarchy_path=$tmp/anarchy
mkdir -p "$stub_bin" "$anarchy_path/default/helpers" "$anarchy_path/config"
for command in anarchy-pkg-add anarchy-pkg-aur-add anarchy-pkg-drop; do
  printf '#!/bin/bash\nprintf "%%s %%s\\n" "%s" "$*" >>"%s"\n' "$command" "$tmp/calls" >"$stub_bin/$command"
done
printf '#!/bin/bash\nprintf "flatpak %%s\\n" "$*" >>"%s"\n' "$tmp/calls" >"$stub_bin/flatpak"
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
chmod +x "$stub_bin"/*

run() {
  local platform=$1
  shift
  rm -f "$tmp/calls" "$tmp/flags-at-hook"
  rm -rf "$tmp/home"
  mkdir -p "$tmp/home"
  HOME="$tmp/home" ANARCHY_PATH="$anarchy_path" ANARCHY_OPT_PATH="$tmp/opt" \
    ANARCHY_SOFTWARE_CATALOG="$ROOT/default/anarchy/software.json" \
    ANARCHY_SOFTWARE_INSTALLERS_DIR="$ROOT/default/anarchy/installers" \
    ANARCHY_PROC_ROOT="$tmp/$platform/proc" \
    PATH="$stub_bin:$tmp/$platform/bin:$ROOT/bin:$PATH" bash "$@" >"$tmp/output" 2>&1
}

# ── Steam ────────────────────────────────────────────────────────────────────

run x86 "$ROOT/bin/anarchy-software" install steam || fail "x86: Steam installs" "$(cat "$tmp/output")"
[[ $(cat "$tmp/calls") == "flatpak install --user -y flathub com.valvesoftware.Steam" ]] ||
  fail "x86: Steam installs via Flatpak" "$(cat "$tmp/calls")"
run x86 "$ROOT/bin/anarchy-software" remove steam || fail "x86: Steam is removed" "$(cat "$tmp/output")"
[[ $(cat "$tmp/calls") == "flatpak uninstall --user -y com.valvesoftware.Steam" ]] ||
  fail "x86: Steam is removed via Flatpak" "$(cat "$tmp/calls")"

# Running Steam is quit before dropping the Flatpak app and removing its data.
touch "$tmp/steam-running"
printf '#!/bin/bash\n[[ -e %s ]]\n' "$tmp/steam-running" >"$stub_bin/pgrep"
STEAM_STOP_FILE="$tmp/steam-running" run x86 "$ROOT/bin/anarchy-software" remove steam ||
  fail "x86: running Steam is stopped and removed" "$(cat "$tmp/output")"
[[ $(head -n 2 "$tmp/calls") == $'pkill -u '"$(id -u)"$' -x steam|steamwebhelper\nflatpak uninstall --user -y com.valvesoftware.Steam' ]] ||
  fail "x86: Steam is stopped before uninstalling" "$(cat "$tmp/calls")"
printf '#!/bin/bash\n[[ -n ${STEAM_RUNNING:-} ]]\n' >"$stub_bin/pgrep"

pass "x86: Steam installs and is removed via Flatpak, stopping a running client first"

run x86 -c '
  export XDG_DATA_HOME="$HOME/custom-data" XDG_CONFIG_HOME="$HOME/custom-config" XDG_CACHE_HOME="$HOME/custom-cache"
  mkdir -p "$HOME/.local/share/Steam" "$HOME/.config/steam" "$HOME/.cache/steam" "$HOME/.var/app/com.valvesoftware.Steam" \
    "$XDG_DATA_HOME/Steam" "$XDG_CONFIG_HOME/steam" "$XDG_CACHE_HOME/steam"
  exec "$1" remove steam
' _ "$ROOT/bin/anarchy-software" || fail "x86: Steam is removed with custom XDG directories" "$(cat "$tmp/output")"
for steam_dir in .local/share/Steam .config/steam .cache/steam .var/app/com.valvesoftware.Steam custom-data/Steam custom-config/steam custom-cache/steam; do
  [[ ! -e $tmp/home/$steam_dir ]] || fail "x86: Steam data is removed from $steam_dir"
done
pass "x86: Steam cleanup includes default and custom XDG directories"

# Battle.net launch sends a transient notification in Integrated mode and still launches.
hint_bin=$tmp/hint-bin
mkdir -p "$hint_bin"
printf '#!/bin/bash\nexit "${HYBRID_GPU:-0}"\n' >"$hint_bin/anarchy-hw-hybrid-gpu"
printf '#!/bin/bash\nprintf "%%s\\n" "$@" >"%s"\n' "$tmp/notify" >"$hint_bin/anarchy-notification-send"
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$tmp/umu" >"$hint_bin/umu-run"
printf '#!/bin/bash\nexit 1\n' >"$hint_bin/pgrep"
printf '#!/bin/bash\necho "[]"\n' >"$hint_bin/hyprctl"
chmod +x "$hint_bin"/*

bnet_home=$tmp/bnet-home
mkdir -p "$bnet_home/Games/battlenet/drive_c/Program Files (x86)/Battle.net"
: >"$bnet_home/Games/battlenet/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
: >"$bnet_home/Games/battlenet/user.reg"

printf '{\n  "mode": "Integrated"\n}\n' >"$tmp/supergfxd-integrated.conf"
printf '{\n  "mode": "Hybrid"\n}\n' >"$tmp/supergfxd-hybrid.conf"
rm -f "$tmp/notify" "$tmp/umu"
HOME="$bnet_home" ANARCHY_PATH="$ROOT" ANARCHY_LANGUAGE_FILE="$tmp/no-lang" \
  ANARCHY_SUPERGFXD_CONF="$tmp/supergfxd-integrated.conf" \
  PATH="$hint_bin:$ROOT/bin:$PATH" bash "$ROOT/bin/anarchy-launch-battlenet" >"$tmp/bnet.out" 2>&1 ||
  fail "Battle.net launches in Integrated mode" "$(cat "$tmp/bnet.out")"
for _ in {1..40}; do [[ -s $tmp/notify ]] && break; sleep 0.05; done
grep -Fxq -- "--transient" "$tmp/notify" &&
  grep -Fxq "Running on integrated GPU" "$tmp/notify" &&
  grep -Fq "Trigger > Hardware > Switch to dGPU" "$tmp/notify" ||
  fail "Battle.net launch sends a transient Switch to dGPU hint in Integrated mode" "$(cat "$tmp/notify" 2>/dev/null)"
[[ -s $tmp/umu ]] || fail "Battle.net still launches after sending the Integrated-mode hint"

printf '{\n  "mode": "Integrated"\n}\n' >"$tmp/supergfxd-integrated.conf"
printf '{\n  "mode": "Hybrid"\n}\n' >"$tmp/supergfxd-hybrid.conf"
rm -f "$tmp/notify" "$tmp/umu"
HOME="$bnet_home" ANARCHY_PATH="$ROOT" ANARCHY_LANGUAGE_FILE="$tmp/no-lang" \
  ANARCHY_SUPERGFXD_CONF="$tmp/supergfxd-hybrid.conf" \
  PATH="$hint_bin:$ROOT/bin:$PATH" bash "$ROOT/bin/anarchy-launch-battlenet" >"$tmp/bnet.out" 2>&1 ||
  fail "Battle.net launches in Hybrid mode" "$(cat "$tmp/bnet.out")"
[[ ! -e $tmp/notify ]] || fail "Battle.net sends no Integrated-mode hint in Hybrid mode" "$(cat "$tmp/notify")"
[[ -s $tmp/umu ]] || fail "Battle.net launches in Hybrid mode"
pass "Battle.net launch sends a transient Switch to dGPU hint only in Integrated mode"
