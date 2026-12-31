#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/home/.config/ghostty" \
  "$tmp/home/.config/foot" "$tmp/home/.config/kitty" "$tmp/home/.config/reynard" "$tmp/dots"

# Stub external commands for reynard-font-set.
cat >"$tmp/bin/fc-list" <<'SH'
#!/bin/bash
printf '%s\n' 'B&H <Mono> "Pro" / 1'\''s'
SH
for cmd in pkill reynard-restart-shell pgrep reynard-hook reynard-notification-send; do
  printf '#!/bin/bash\nexit 0\n' >"$tmp/bin/$cmd"
done
chmod +x "$tmp/bin/"*

printf 'font-family = "Old"\nfont-size = 9\n' >"$tmp/dots/ghostty.conf"
printf 'font=Old:size=11\n' >"$tmp/dots/foot.ini"
printf '[font]\nbase-size = 12\n' >"$tmp/dots/shell.toml"
ln -s "$tmp/dots/ghostty.conf" "$tmp/home/.config/ghostty/config"
ln -s "$tmp/dots/foot.ini" "$tmp/home/.config/foot/foot.ini"
ln -s "$tmp/dots/shell.toml" "$tmp/home/.config/reynard/shell.toml"

font_name='B&H <Mono> "Pro" / 1'\''s'
HOME="$tmp/home" PATH="$tmp/bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-font-set" "$font_name"

[[ -L "$tmp/home/.config/ghostty/config" && -L "$tmp/home/.config/foot/foot.ini" ]] ||
  fail "reynard-font-set preserves symlinked terminal configs"
grep -Fxq 'font-family = "B&H <Mono> \"Pro\" / 1'\''s"' "$tmp/dots/ghostty.conf" ||
  fail "reynard-font-set escapes sed and quote chars in ghostty config" "$(<"$tmp/dots/ghostty.conf")"
grep -Fxq 'font=B&H <Mono> "Pro" / 1'\''s:size=11' "$tmp/dots/foot.ini" ||
  fail "reynard-font-set escapes sed chars in foot.ini" "$(<"$tmp/dots/foot.ini")"
grep -Fq '<string>B&amp;H &lt;Mono&gt; &quot;Pro&quot; / 1&apos;s</string>' "$tmp/home/.config/fontconfig/fonts.conf" ||
  fail "reynard-font-set XML-escapes fontconfig family names" "$(<"$tmp/home/.config/fontconfig/fonts.conf")"
pass "reynard-font-set escapes special characters and preserves symlinked configs"

# Editor settings are JSON with comments and trailing commas, edited in place.
editors="$tmp/editors/.config"
mkdir -p "$editors/Code/User" "$editors/VSCodium/User" "$editors/zed"
printf '{}\n' >"$editors/Code/User/settings.json"
printf '{ // "editor.fontFamily": "no"\n  "[md]": {"editor.fontFamily": "nested"},\n  "editor.fontFamily": "Old", /* mine */\n}\n' >"$editors/VSCodium/User/settings.json"
printf '{\n  "vim_mode": true,\n}\n' >"$editors/zed/settings.json"
HOME="$tmp/editors" "$ROOT/bin/reynard-font-set-editors" "New NF"
jq -e '. == {"editor.fontFamily": "'\''New NF'\'', monospace"}' "$editors/Code/User/settings.json" >/dev/null ||
  fail "the font goes into empty editor settings" "$(<"$editors/Code/User/settings.json")"
[[ $(<"$editors/VSCodium/User/settings.json") == $'{ // "editor.fontFamily": "no"\n  "[md]": {"editor.fontFamily": "nested"},\n  "editor.fontFamily": "\'New NF\', monospace", /* mine */\n}' ]] ||
  fail "only the editor's own font is replaced" "$(<"$editors/VSCodium/User/settings.json")"
[[ $(<"$editors/zed/settings.json") == $'{\n  "buffer_font_family": "New NF",\n  "vim_mode": true,\n}' ]] ||
  fail "the font joins the settings there are" "$(<"$editors/zed/settings.json")"
HOME="$tmp/editors" "$ROOT/bin/reynard-font-set-editors" --missing "$editors/zed/settings.json"
grep -Fq '"New NF"' "$editors/zed/settings.json" || fail "a font already chosen stays"
pass "reynard-font-set-editors edits only the font, and leaves comments alone"

# Headless, as install sets a language's font, it writes the configs and signals,
# restarts and notifies nothing.
mkdir -p "$tmp/headless-bin" "$tmp/headless-home/.config/ghostty" "$tmp/headless-home/.config/kitty"
printf '#!/bin/bash\necho "Maple Mono NF CN"\n' >"$tmp/headless-bin/fc-list"
for cmd in pkill reynard-restart-shell reynard-hook reynard-notification-send; do
  printf '#!/bin/bash\necho "%s $*" >>"%s"\n' "$cmd" "$tmp/headless-session.log" >"$tmp/headless-bin/$cmd"
done
chmod +x "$tmp/headless-bin/"*
printf 'font-family = "Old"\n' >"$tmp/headless-home/.config/ghostty/config"
printf 'font_family Old\n' >"$tmp/headless-home/.config/kitty/kitty.conf"
HOME="$tmp/headless-home" REYNARD_FONT_HEADLESS=1 PATH="$tmp/headless-bin:$tmp/bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-font-set" "Maple Mono NF CN"
grep -Fxq 'font-family = "Maple Mono NF CN"' "$tmp/headless-home/.config/ghostty/config" &&
  grep -Fxq 'font_family Maple Mono NF CN' "$tmp/headless-home/.config/kitty/kitty.conf" &&
  grep -Fq '<string>Maple Mono NF CN</string>' "$tmp/headless-home/.config/fontconfig/fonts.conf" ||
  fail "a headless font set writes the terminal configs and the monospace default"
[[ ! -e $tmp/headless-session.log ]] || fail "a headless font set signals no session" "$(<"$tmp/headless-session.log")"
pass "reynard-font-set headless writes the font and touches no session"

# On an account with no terminal configs, the font goes where the system's read it
# and the user's own folders stay empty.
mkdir -p "$tmp/seed-bin" "$tmp/seed-home"
printf '#!/bin/bash\necho "Maple Mono NF CN"\n' >"$tmp/seed-bin/fc-list"
for cmd in pkill reynard-restart-shell reynard-hook reynard-notification-send; do
  printf '#!/bin/bash\nexit 0\n' >"$tmp/seed-bin/$cmd"
done
chmod +x "$tmp/seed-bin/"*
HOME="$tmp/seed-home" REYNARD_FONT_HEADLESS=1 PATH="$tmp/seed-bin:$ROOT/bin:$PATH" \
  "$ROOT/bin/reynard-font-set" "Maple Mono NF CN"
grep -Fxq 'font_family Maple Mono NF CN' "$tmp/seed-home/.local/state/reynard/terminal/kitty.conf" ||
  fail "reynard-font-set keeps the font for a terminal without a config"
[[ ! -e $tmp/seed-home/.config/kitty && ! -e $tmp/seed-home/.config/foot && ! -e $tmp/seed-home/.config/ghostty ]] ||
  fail "reynard-font-set creates no terminal config"
pass "reynard-font-set leaves a fresh account's terminal folders alone"

# The picker lists dual-width fonts (spacing 90), as Maple Mono NF CN reports,
# beside single-width ones, each once.
mkdir -p "$tmp/list-bin"
cat >"$tmp/list-bin/fc-list" <<'SH'
#!/bin/bash
[[ $2 == "-f" && $3 == '%{family[0]}\n' ]] || exit 1
case $1 in
:spacing=100:charset=*) printf '%s\n' "JetBrainsMono Nerd Font" "Noto Color Emoji" "Reynard" ;;
:spacing=90:charset=*) printf '%s\n' "Maple Mono NF CN" "Maple Mono NF CN" ;;
esac
SH
chmod +x "$tmp/list-bin/fc-list"
[[ $(PATH="$tmp/list-bin:$PATH" "$ROOT/bin/reynard-font-list") == $'JetBrainsMono Nerd Font\nMaple Mono NF CN' ]] ||
  fail "the font list offers single and dual width monospace fonts once each" "$(PATH="$tmp/list-bin:$PATH" "$ROOT/bin/reynard-font-list")"
pass "the font list offers single and dual width monospace fonts once each"

# Stub gsettings and treat foot as not running for reynard-display-text-size
# (after reynard-font-set has run with the original pgrep=0 stub above).
printf '#!/bin/bash\nexit 0\n' >"$tmp/bin/gsettings"
printf '#!/bin/bash\nexit 1\n' >"$tmp/bin/pgrep"
chmod +x "$tmp/bin/gsettings" "$tmp/bin/pgrep"

HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp" PATH="$tmp/bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-display-text-size" 16 >/dev/null
[[ -L "$tmp/home/.config/reynard/shell.toml" && -L "$tmp/home/.config/ghostty/config" && -L "$tmp/home/.config/foot/foot.ini" ]] ||
  fail "reynard-display-text-size preserves symlinked configs"
grep -Fxq 'base-size = 16' "$tmp/dots/shell.toml" ||
  fail "reynard-display-text-size writes through symlinked shell.toml" "$(<"$tmp/dots/shell.toml")"
grep -Fxq 'font-size = 12' "$tmp/dots/ghostty.conf" ||
  fail "reynard-display-text-size writes through symlinked ghostty config" "$(<"$tmp/dots/ghostty.conf")"
grep -Fxq 'font=B&H <Mono> "Pro" / 1'\''s:size=12' "$tmp/dots/foot.ini" ||
  fail "reynard-display-text-size writes through symlinked foot.ini" "$(<"$tmp/dots/foot.ini")"
HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp" PATH="$tmp/bin:$ROOT/bin:$PATH" "$ROOT/bin/reynard-display-text-size" reset >/dev/null
[[ -L "$tmp/home/.config/reynard/shell.toml" ]] ||
  fail "reynard-display-text-size reset preserves symlinked shell.toml"
! grep -q 'base-size' "$tmp/dots/shell.toml" ||
  fail "reynard-display-text-size reset clears base-size in symlinked shell.toml" "$(<"$tmp/dots/shell.toml")"
pass "reynard-display-text-size preserves symlinked shell and terminal configs"

# Clipboard helpers fail cleanly on missing --history-index value instead of looping.
for helper in reynard-clipboard-open reynard-clipboard-paste-text; do
  if timeout 2s "$ROOT/bin/$helper" --history-index >/dev/null 2>&1; then
    fail "$helper rejects --history-index without a value"
  else
    status=$?
    (( status != 124 )) || fail "$helper hangs when --history-index has no value"
  fi
done
pass "clipboard helpers fail cleanly when --history-index lacks a value"

cat >"$tmp/bin/wl-copy" <<SH
#!/bin/bash
cat >"$tmp/wl-copy-out"
SH
cat >"$tmp/bin/wtype" <<SH
#!/bin/bash
printf '%s\n' "\$*" >"$tmp/wtype-out"
SH
chmod +x "$tmp/bin/wl-copy" "$tmp/bin/wtype"

HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-clipboard-paste-text" "-leading-dash"
[[ $(<"$tmp/wtype-out") == "-- -leading-dash" ]] ||
  fail "reynard-clipboard-paste-text separates leading-dash text from wtype options" "$(<"$tmp/wtype-out")"
pass "reynard-clipboard-paste-text passes -- before typed text"

# reynard-transcode percent-encodes file:// clipboard URIs for paths with spaces and special chars.
cat >"$tmp/bin/file" <<'SH'
#!/bin/bash
echo "image/png"
SH
cat >"$tmp/bin/magick" <<'SH'
#!/bin/bash
printf 'out' >"${@: -1}"
SH
chmod +x "$tmp/bin/file" "$tmp/bin/magick"

mkdir -p "$tmp/pics"
printf 'in' >"$tmp/pics/My Photo 100% #1.png"
HOME="$tmp/home" PATH="$tmp/bin:$ROOT/bin:$PATH" \
  "$ROOT/bin/reynard-transcode" "$tmp/pics/My Photo 100% #1.png" jpg low >/dev/null
[[ $(<"$tmp/wl-copy-out") == "file://$tmp/pics/My%20Photo%20100%25%20%231-low.jpg" ]] ||
  fail "reynard-transcode percent-encodes special characters in clipboard file URIs" "$(<"$tmp/wl-copy-out")"
pass "reynard-transcode percent-encodes clipboard file URIs"

# reynard-hyprland-window-pop exits cleanly without dispatching on an empty workspace,
# batches focused window operations, falls back when Lua dispatchers are rejected,
# and avoids replaying toggles after a partial batch failure.
cat >"$tmp/bin/hyprctl" <<SH
#!/bin/bash
if [[ \$1 == "activewindow" ]]; then
  if [[ -n \${POP_ACTIVE_JSON:-} ]]; then
    printf '%s\n' "\$POP_ACTIVE_JSON"
  else
    echo '{}'
  fi
  exit 0
fi
printf '%s\n' "\$*" >>"$tmp/hyprctl-pop-calls"
if [[ \$1 == "--batch" ]]; then
  case "\${POP_BATCH_MODE:-ok}" in
    ok)
      IFS=';' read -ra cmds <<<"\$2"
      for _ in "\${cmds[@]}"; do printf 'ok\n\n\n'; done
      ;;
    reject)
      IFS=';' read -ra cmds <<<"\$2"
      for _ in "\${cmds[@]}"; do printf 'Invalid dispatcher\n\n\n'; done
      ;;
    partial)
      printf 'ok\n\n\nInvalid dispatcher\n\n\nok\n'
      ;;
    fail)
      exit 1
      ;;
  esac
elif [[ \$1 == "dispatch" && \$2 == hl.dsp.* && \${POP_BATCH_MODE:-ok} == "reject" ]]; then
  exit 1
fi
SH
chmod +x "$tmp/bin/hyprctl"

rm -f "$tmp/hyprctl-pop-calls"
PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-hyprland-window-pop"
[[ ! -e "$tmp/hyprctl-pop-calls" ]] ||
  fail "reynard-hyprland-window-pop does not dispatch when no window is focused" "$(<"$tmp/hyprctl-pop-calls")"
pass "reynard-hyprland-window-pop exits cleanly on an empty workspace"

rm -f "$tmp/hyprctl-pop-calls"
POP_ACTIVE_JSON='{"address":"0x1234","pinned":false}' POP_BATCH_MODE=ok \
  PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-hyprland-window-pop" 1200 800
(( $(wc -l <"$tmp/hyprctl-pop-calls") == 1 )) &&
  grep -Fq 'hl.dsp.window.float({ window = "address:0x1234", action = "on" })' "$tmp/hyprctl-pop-calls" &&
  grep -Fq 'hl.dsp.window.center({ window = "address:0x1234" })' "$tmp/hyprctl-pop-calls" &&
  grep -Fq 'hl.dsp.window.tag({ window = "address:0x1234", tag = "+pop" })' "$tmp/hyprctl-pop-calls" ||
  fail "reynard-hyprland-window-pop batches unpinned window pop in one IPC call" "$(<"$tmp/hyprctl-pop-calls")"

rm -f "$tmp/hyprctl-pop-calls"
POP_ACTIVE_JSON='{"address":"0x1234","pinned":true}' POP_BATCH_MODE=ok \
  PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-hyprland-window-pop"
(( $(wc -l <"$tmp/hyprctl-pop-calls") == 1 )) &&
  grep -Fq 'hl.dsp.window.pin({ window = "address:0x1234" })' "$tmp/hyprctl-pop-calls" &&
  grep -Fq 'hl.dsp.window.tag({ window = "address:0x1234", tag = "-pop" })' "$tmp/hyprctl-pop-calls" ||
  fail "reynard-hyprland-window-pop batches pinned window unpop in one IPC call" "$(<"$tmp/hyprctl-pop-calls")"

rm -f "$tmp/hyprctl-pop-calls"
POP_ACTIVE_JSON='{"address":"0x1234","pinned":true}' POP_BATCH_MODE=reject \
  PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-hyprland-window-pop"
grep -Fq 'dispatch pin address:0x1234' "$tmp/hyprctl-pop-calls" &&
  grep -Fq 'dispatch togglefloating address:0x1234' "$tmp/hyprctl-pop-calls" &&
  grep -Fq 'dispatch tagwindow -pop address:0x1234' "$tmp/hyprctl-pop-calls" ||
  fail "reynard-hyprland-window-pop falls back to legacy dispatchers when batch replies reject Lua" "$(<"$tmp/hyprctl-pop-calls")"

rm -f "$tmp/hyprctl-pop-calls"
if POP_ACTIVE_JSON='{"address":"0x1234","pinned":true}' POP_BATCH_MODE=partial \
  PATH="$tmp/bin:$PATH" "$ROOT/bin/reynard-hyprland-window-pop"; then
  fail "reynard-hyprland-window-pop fails cleanly on partial batch failure"
fi
(( $(wc -l <"$tmp/hyprctl-pop-calls") == 1 )) ||
  fail "reynard-hyprland-window-pop does not replay toggles after a partial batch failure" "$(<"$tmp/hyprctl-pop-calls")"
pass "reynard-hyprland-window-pop batches dispatches and handles fallback safely"
