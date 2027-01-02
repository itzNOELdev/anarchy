#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. Tests default apps, hotkeys,
# xdg-open routing, offline Neovim editing, private browsing, file chooser portal,
# and Ghostty config layering/reload.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

expect() {
  local description=$1
  shift
  if "$@"; then
    printf 'ok - %s\n' "$description"
  else
    printf 'not ok - %s\n' "$description" >&2
    return 1
  fi
}

apps_failures=0
check() {
  expect "$@" || apps_failures=$((apps_failures + 1))
}

window_exists() {
  local pattern=$1
  session_vm hyprctl -j clients | jq -e --arg p "$pattern" \
    'any(.[]; (.class | test($p; "i")) or (.initialClass | test($p; "i")))' >/dev/null
}

window_count() {
  local pattern=$1
  session_vm hyprctl -j clients | jq -r --arg p "$pattern" \
    '[.[] | select((.class | test($p; "i")) or (.initialClass | test($p; "i")))] | length'
}

no_windows() {
  (( $(window_count "$1") == 0 ))
}

close_windows() {
  local pattern=$1 address
  while read -r address; do
    [[ -n $address ]] || continue
    session_vm hyprctl dispatch "hl.dsp.window.close({ window = \"address:$address\" })" >/dev/null || true
  done < <(session_vm hyprctl -j clients | jq -r --arg p "$pattern" \
    '.[] | select((.class | test($p; "i")) or (.initialClass | test($p; "i"))) | .address')
  # A window left open would pass the next check for the same app.
  check "$pattern closes" wait_for 10 no_windows "$pattern"
}

expect "greetd shows the Reynard greeter" wait_for 100 greeter_visible
sleep 2
type_password
expect "fresh reaches the desktop" wait_for 100 shell_ready

# 1. Terminal hotkey opens Ghostty with layered config args and live SIGUSR2 reload.
qmp keys meta_l-ret
check "SUPER+RETURN opens Ghostty" wait_for 20 window_exists '^com\.mitchellh\.ghostty$'
sleep 1
qmp screenshot "$out/ghostty.png"

check "Ghostty uses layered image + theme + optional user configs" session_vm bash -ec '
  pid=$(pgrep -u fresh -nx ghostty)
  tr "\0" "\n" <"/proc/$pid/cmdline" | grep -Fxq -- "--config-default-files=false"
  tr "\0" "\n" <"/proc/$pid/cmdline" | grep -Fxq -- "--config-file=/usr/share/reynard/config/ghostty/config"
  tr "\0" "\n" <"/proc/$pid/cmdline" | grep -Fxq -- "--config-file=?$HOME/.local/state/reynard/current/theme/ghostty.conf"
  tr "\0" "\n" <"/proc/$pid/cmdline" | grep -Fxq -- "--config-file=?$HOME/.config/ghostty/config"
  tr "\0" "\n" <"/proc/$pid/cmdline" | grep -Fxq -- "--config-file=?$HOME/.config/ghostty/config.ghostty"
'

check "Ghostty reloads user override via SIGUSR2" session_vm bash -ec '
  mkdir -p "$HOME/.config/ghostty"
  printf "background = #3a1f3d\n" >"$HOME/.config/ghostty/config"
  pid=$(pgrep -u fresh -nx ghostty)
  kill -USR2 "$pid"
'
sleep 1
qmp screenshot "$out/ghostty-reloaded.png"
check "Ghostty user override wins over theme after SIGUSR2" python3 - "$out/ghostty-reloaded.png" <<'PY'
from PIL import Image
import sys
r, g, b = Image.open(sys.argv[1]).convert("RGB").getpixel((640, 200))
assert abs(r - 0x3a) <= 4 and abs(g - 0x1f) <= 4 and abs(b - 0x3d) <= 4, f"unexpected pixel {(r, g, b)}"
PY
session_vm bash -ec 'rm -f "$HOME/.config/ghostty/config"'
close_windows '^com\.mitchellh\.ghostty$'

# 2. Browser hotkey opens Helium, and Ctrl+O uses Stash file chooser portal.
qmp keys meta_l-shift-b
check "SUPER+SHIFT+B opens Helium" wait_for 25 window_exists '^helium$'
sleep 2
qmp screenshot "$out/helium.png"

qmp keys ctrl-o
check "browser file chooser opens via Stash portal" wait_for 20 window_exists '^stash-chooser$'
sleep 1
qmp screenshot "$out/browser-chooser.png"
qmp keys esc
wait_for 10 no_windows '^stash-chooser$' || true
close_windows '^helium$'

# 3. Private browser hotkey opens an incognito Helium window.
qmp keys meta_l-shift-alt-b
check "SUPER+SHIFT+ALT+B opens private Helium window" wait_for 25 session_vm bash -ec '
  hyprctl -j clients | jq -e "any(.[]; (.class | test(\"^helium$\"; \"i\")) and (.title | test(\"Incognito\"; \"i\")))" >/dev/null
'
sleep 1
qmp screenshot "$out/helium-private.png"
close_windows '^helium$'

# 4. File manager hotkey opens Stash.
qmp keys meta_l-shift-f
check "SUPER+SHIFT+F opens Stash" wait_for 20 window_exists '^stash$'
sleep 1
qmp screenshot "$out/stash.png"
close_windows '^stash$'

# 5. Neovim installs, takes Reynard's setup, and the editor hotkey opens it.
check "Neovim installs and takes Reynard's setup" session_vm bash -ec '
  reynard-software install nvim
  timeout 60 script -qec "nvim +qa" /dev/null >/dev/null
  test -f "$HOME/.config/nvim/lua/plugins/all-themes.lua"
'
qmp keys meta_l-shift-n
check "SUPER+SHIFT+N opens Neovim" wait_for 20 window_exists '^org\.reynard\.nvim$'
sleep 1
qmp screenshot "$out/nvim.png"
close_windows '^org\.reynard\.nvim$'

# 6. xdg-open routes HTTPS URL, directory, .txt, and .pdf to the right apps.
session_vm bash -ec '
  printf "hello from reynard\n" >"$HOME/sample.txt"
  cat >"$HOME/sample.pdf" <<'\''EOF'\''
%PDF-1.4
1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj
2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj
3 0 obj<</Type/Page/MediaBox[0 0 200 200]/Parent 2 0 R>>endobj
xref
0 4
0000000000 65535 f 
0000000009 00000 n 
0000000052 00000 n 
0000000101 00000 n 
trailer<</Size 4/Root 1 0 R>>
startxref
163
%%EOF
EOF
'

session_vm bash -ec 'nohup xdg-open https://example.com >/dev/null 2>&1 &'
check "xdg-open opens HTTPS URL in Helium" wait_for 25 window_exists '^helium$'
close_windows '^helium$'

session_vm bash -ec 'nohup xdg-open "$HOME/Pictures" >/dev/null 2>&1 &'
check "xdg-open opens directory in Stash" wait_for 20 window_exists '^stash$'
close_windows '^stash$'

session_vm bash -ec 'nohup xdg-open "$HOME/sample.txt" >/dev/null 2>&1 &'
check "xdg-open opens .txt in Neovim" wait_for 20 window_exists '^org\.reynard\.nvim$'
close_windows '^org\.reynard\.nvim$'

session_vm bash -ec 'nohup xdg-open "$HOME/sample.pdf" >/dev/null 2>&1 &'
check "xdg-open opens .pdf in Papers" wait_for 25 window_exists '^org\.gnome\.Papers$'
close_windows '^org\.gnome\.Papers$'

# 7. Neovim edits offline with empty user caches.
check "Neovim edits offline with empty caches" session_vm bash -ec '
  rm -rf "$HOME/.cache/nvim" "$HOME/.local/state/nvim"
  printf "before\n" >"$HOME/offline.txt"
  unshare -rn nvim --headless -n -c "s/before/after/" -c "wq" "$HOME/offline.txt" >/tmp/nvim-offline.log 2>&1 || {
    cat /tmp/nvim-offline.log >&2
    exit 1
  }
  grep -qxF "after" "$HOME/offline.txt"
'

(( apps_failures == 0 ))
