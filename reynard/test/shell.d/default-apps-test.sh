#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
installed_dir="$test_tmp/installed"
install_log="$test_tmp/install-log"
terminal_log="$test_tmp/terminal-log"
notification_log="$test_tmp/notification-log"
setup_log="$test_tmp/setup-log"
browser_file="$test_tmp/browser"
mkdir -p "$mock_bin" "$test_home/.config" "$installed_dir"

cat >"$mock_bin/reynard-cmd-missing" <<'SH'
#!/bin/bash
[[ ! -e $REYNARD_TEST_INSTALLED_DIR/$1 ]]
SH

cat >"$mock_bin/reynard-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_TERMINAL_LOG"
SH

cat >"$mock_bin/reynard-notification-send" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >>"$REYNARD_TEST_NOTIFICATION_LOG"
SH

cat >"$mock_bin/reynard-test-setup-call" <<'SH'
#!/bin/bash
printf '%s:%s\n' "${0##*/}" "$*" >>"$REYNARD_TEST_SETUP_LOG"
[[ ${REYNARD_TEST_SETUP_FAIL:-} != "${0##*/}" ]]
SH

cat >"$mock_bin/sudo" <<'SH'
#!/bin/bash
printf 'sudo:%s\n' "$*" >>"$REYNARD_TEST_SETUP_LOG"
[[ ${REYNARD_TEST_SETUP_FAIL:-} != "sudo" ]]
SH

cat >"$mock_bin/xdg-settings" <<'SH'
#!/bin/bash
case $1 in
get) [[ -f $REYNARD_TEST_BROWSER_FILE ]] && cat "$REYNARD_TEST_BROWSER_FILE" ;;
set)
  printf '%s\n' "$3" >"$REYNARD_TEST_BROWSER_FILE"
  # xdg-settings only answers an entry that is installed, so leave one behind
  # for reynard-cmd-default-browser to find.
  mkdir -p "$HOME/.local/share/applications"
  printf '[Desktop Entry]\nExec=true %%U\n' >"$HOME/.local/share/applications/$3"
  ;;
esac
SH

cat >"$mock_bin/reynard-test-installer" <<'SH'
#!/bin/bash
installer=${0##*/}

case $installer in
  reynard-software)
    if [[ ${1:-} == "detect" ]]; then
      [[ ${REYNARD_TEST_DETECT_ID:-} == "$2" ]]
      exit $?
    fi
    [[ ${1:-} == "install" ]] || exit 1
    software_id=$2
    printf 'software:%s\n' "$software_id" >>"$REYNARD_TEST_INSTALL_LOG"
    case $software_id in
    chromium) command=chromium ;;
    brave) command=brave ;;
    brave-origin) command=brave-origin ;;
    edge) command=microsoft-edge-stable ;;
    firefox) command=firefox ;;
    zen) command=zen-browser ;;
    ladybird) command=ladybird ;;
    vscode) command=code ;;
    cursor) command=cursor ;;
    zed) command=zeditor ;;
    sublime) command=subl ;;
    helix) command=helix ;;
    vim) command=vim ;;
    emacs) command=emacs ;;
    nvim) command=nvim ;;
    esac
    ;;
esac

[[ ${REYNARD_TEST_INSTALL_FAIL:-false} != "true" ]] || exit 1
touch "$REYNARD_TEST_INSTALLED_DIR/$command"
SH

ln -s reynard-test-installer "$mock_bin/reynard-software"
for setup_command in \
  reynard-theme-set-browser \
  reynard-theme-set-vscode \
  reynard-theme-set-sublime \
  reynard-theme-set-zed; do
  ln -s reynard-test-setup-call "$mock_bin/$setup_command"
done

chmod +x "$mock_bin"/*

export HOME="$test_home"
# The user's and system's XDG dirs would win over HOME; keep every read and write in the test sandbox.
export XDG_CONFIG_HOME="$test_home/.config" XDG_CONFIG_DIRS="$test_tmp/etc"
export XDG_DATA_HOME="$test_home/.local/share" XDG_DATA_DIRS="$test_tmp/system"
export PATH="$mock_bin:$ROOT/bin:$PATH"
export REYNARD_PATH="$ROOT"
export REYNARD_TEST_INSTALLED_DIR="$installed_dir"
export REYNARD_TEST_INSTALL_LOG="$install_log"
export REYNARD_TEST_TERMINAL_LOG="$terminal_log"
export REYNARD_TEST_NOTIFICATION_LOG="$notification_log"
export REYNARD_TEST_SETUP_LOG="$setup_log"
export REYNARD_TEST_BROWSER_FILE="$browser_file"

assert_missing_opens_installer() {
  local type=$1
  local selection=$2

  : >"$terminal_log"
  "reynard-default-$type" "$selection"
  mapfile -d '' -t terminal_args <"$terminal_log"
  [[ ${terminal_args[*]} == "reynard-default-$type --install $selection" ]] ||
    fail "missing $selection opens its default installer in a terminal"
}

browser_cases=(
  'chromium chromium software:chromium'
  'brave brave software:brave'
  'brave-origin brave-origin software:brave-origin'
  'edge microsoft-edge-stable software:edge'
  'firefox firefox software:firefox'
  'zen zen-browser software:zen'
  'ladybird ladybird software:ladybird'
)

terminal_cases=(
  'foot foot.desktop'
  'ghostty com.mitchellh.ghostty.desktop'
  'kitty kitty.desktop'
)

editor_cases=(
  'code code software:vscode'
  'cursor cursor software:cursor'
  'zed zeditor software:zed'
  'sublime subl software:sublime'
  'helix helix software:helix'
  'vim vim software:vim'
  'emacs emacs software:emacs'
  'nvim nvim software:nvim'
)

for entry in "${browser_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  assert_missing_opens_installer browser "$selection"
done
for entry in "${editor_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  assert_missing_opens_installer editor "$selection"
done
pass "missing defaults open visible installers for every supported app"

for entry in "${browser_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  rm -f "$installed_dir/$command"
  : >"$install_log"
  reynard-default-browser --install "$selection"
  [[ $(<"$install_log") == "$installer" ]] || fail "$selection uses its browser installer"
  [[ $(reynard-default-browser) == "$selection" ]] || fail "$selection becomes the default browser after installation"
done
pass "browser defaults install every missing browser before selection"

: >"$install_log"
: >"$terminal_log"
: >"$installed_dir/helium"
reynard-default-browser "helium"
[[ $(reynard-default-browser) == "helium" ]] || fail "helium becomes default when packaged"
[[ ! -s $install_log && ! -s $terminal_log ]] || fail "helium skips package installation"
rm -f "$installed_dir/helium"
if reynard-default-browser "helium" >/dev/null 2>&1; then
  fail "helium errors cleanly when its image binary is missing"
fi
: >"$installed_dir/helium"
pass "the image's own browser is selected without installing and rejected when missing"

reynard-default-browser zen
rm -f "$installed_dir/chromium"
if REYNARD_TEST_INSTALL_FAIL=true \
  reynard-default-browser --install chromium >"$test_tmp/browser-package-failure" 2>&1; then
  fail "failed Chromium installation returns an error"
fi
[[ $(reynard-default-browser) == "zen" ]] || fail "failed Chromium installation preserves the default browser"
[[ ! -e $installed_dir/chromium ]] || fail "failed Chromium installation does not mark it installed"
pass "failed Chromium installation preserves the current default"

for entry in "${terminal_cases[@]}"; do
  read -r selection desktop_id <<<"$entry"
  : >"$installed_dir/$selection"
  reynard-default-terminal "$selection"
  [[ $(tail -n 1 "$test_home/.config/xdg-terminals.list") == "$desktop_id" ]] ||
    fail "$selection becomes the default terminal when installed"
  rm -f "$installed_dir/$selection"
  if reynard-default-terminal "$selection" >/dev/null 2>&1; then
    fail "$selection errors cleanly when its image binary is missing"
  fi
  : >"$installed_dir/$selection"
done
pass "terminal defaults select packaged terminals and reject missing ones"

: >"$installed_dir/fish"
mkdir -p "$test_home/.config/foot"
printf '[main]\nfont=Mono\nshell=/old\n' >"$test_home/.config/foot/foot.ini"
reynard-default-shell fish
[[ $(reynard-default-shell) == "fish" ]] || fail "Fish becomes the default shell"
chosen="$test_home/.local/state/reynard/terminal"
grep -Fxq "shell=/usr/bin/fish" "$chosen/foot.ini" && grep -Fxq "shell /usr/bin/fish" "$chosen/kitty.conf" &&
  grep -Fxq "command = /usr/bin/fish" "$chosen/ghostty.conf" || fail "every terminal opens the chosen shell"
foot_include="include=-~/.local/state/reynard/terminal/foot.ini"
[[ $(<"$test_home/.config/foot/foot.ini") == "[main]"$'\n'"$foot_include"$'\nfont=Mono\nshell=/usr/bin/fish' ]] ||
  fail "a shell the user's own Foot config names is changed too" "$(<"$test_home/.config/foot/foot.ini")"
[[ ! -e $test_home/.config/kitty && ! -e $test_home/.config/ghostty ]] ||
  fail "choosing a shell leaves the terminals' folders alone"
printf '#!/bin/bash\necho "tester:x:$UID:$UID::/home/tester:/bin/bash"\n' >"$mock_bin/getent"
chmod +x "$mock_bin/getent"
: >"$installed_dir/bash"
reynard-default-shell bash
[[ $(<"$test_home/.config/foot/foot.ini") == "[main]"$'\n'"$foot_include"$'\nfont=Mono' ]] ||
  fail "the login shell needs no line in Foot's config" "$(<"$test_home/.config/foot/foot.ini")"
! grep -rq "bin/fish" "$chosen" || fail "the login shell needs no line of its own"
if reynard-default-shell nushell >/dev/null 2>&1; then
  fail "a missing shell is not selected"
fi
pass "the default shell is written to the terminals and leaves with the login shell"

printf '[main]\nfont=Mono:weight=bold:size=11, Other:size=4\n' >"$test_home/.config/foot/foot.ini"
reynard-terminal-config font 'A & B/C "D"'
reynard-terminal-config size 14
[[ $(reynard-terminal-config size) == "14" ]] || fail "the terminals' text size is read back"
grep -Fxq 'font=A & B/C "D":weight=bold:size=14' "$test_home/.config/foot/foot.ini" ||
  fail "the user's own Foot font follows, with its options" "$(<"$test_home/.config/foot/foot.ini")"
grep -Fxq 'font-family = "A & B/C \"D\""' "$chosen/ghostty.conf" || fail "Ghostty takes a quoted font name"
grep -Fxq 'font_size 14' "$chosen/kitty.conf" && grep -Fxq 'font_family A & B/C "D"' "$chosen/kitty.conf" ||
  fail "a new size keeps the font chosen before it"
pass "the terminals' font and size are kept outside the user's configs"

for entry in "${editor_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  [[ $selection == "nvim" ]] && continue
  rm -f "$installed_dir/$command"
  : >"$install_log"
  reynard-default-editor --install "$selection"
  [[ $(<"$install_log") == "$installer" ]] || fail "$selection uses its editor installer"
  [[ $(reynard-default-editor) == "$selection" ]] || fail "$selection becomes the default editor after installation"
done
pass "editor defaults install every missing editor before selection"

# Neovim is part of the base image, not a package reynard-software installs.
rm -f "$installed_dir/nvim"
: >"$install_log"
if output=$(reynard-default-editor --install nvim 2>&1); then
  fail "a missing Neovim is not treated as an installable package"
fi
[[ $output == *"ships in the base image"* ]] ||
  fail "a missing Neovim explains that it ships in the base image"
[[ ! -s $install_log ]] || fail "a missing Neovim never reaches the software installer"
: >"$installed_dir/nvim"

# A Flatpak editor has no native command, but catalog detection still selects it.
rm -f "$installed_dir/code"
: >"$install_log"
REYNARD_TEST_DETECT_ID=vscode reynard-default-editor --install code
[[ ! -s $install_log ]] || fail "a detected Flatpak VS Code skips the installer"
REYNARD_TEST_DETECT_ID=vscode reynard-default-editor >"$test_tmp/editor-get"
[[ $(<"$test_tmp/editor-get") == "code" ]] || fail "a detected Flatpak VS Code becomes the default"
grep -Fxq 'reynard-theme-set-vscode:' "$setup_log" ||
  fail "picking VS Code themes it on selection"
: >"$installed_dir/code"
pass "a detected Flatpak editor is selected without a native command"

# A stored editor that has been removed reports the fallback that launches,
# without rewriting the stored choice.
: >"$installed_dir/vim"
reynard-default-editor vim
rm -f "$installed_dir/vim"
[[ $(reynard-default-editor) == "nvim" ]] ||
  fail "a removed default editor reports nvim, the fallback that launches"
[[ $(<"$test_home/.local/state/reynard/defaults/editor") == "vim" ]] ||
  fail "reporting the fallback leaves the stored editor choice alone"
: >"$installed_dir/vim"
pass "a removed default editor reports the fallback it launches"

: >"$install_log"
: >"$terminal_log"
reynard-default-browser zen
reynard-default-terminal kitty
reynard-default-editor nvim
[[ ! -s $install_log && ! -s $terminal_log ]] || fail "installed defaults skip installation"
pass "installed defaults are selected immediately"

# Picking an editor points every text type at the editor handler in the
# user's mimeapps.list, replacing what was there and keeping everything else.
mimeapps="$test_home/.config/mimeapps.list"
dotfiles_list="$test_tmp/dotfiles-mimeapps.list"
printf '[Added Associations]\ntext/plain=nvim.desktop;\n\n[Default Applications]\nimage/png=imv.desktop\ntext/plain=nvim.desktop\ntext/x-tex=code.desktop\n' >"$dotfiles_list"
ln -sf "$dotfiles_list" "$mimeapps"
reynard-default-editor vim
handler_types=$(sed -n 's/^MimeType=//p' "$ROOT/applications/reynard-launch-editor.desktop" | tr ';' '\n' | sed '/^$/d')
while read -r type; do
  [[ $(grep -cxF "$type=reynard-launch-editor.desktop" "$mimeapps") == 1 ]] || fail "picking an editor points $type at the editor handler once"
done <<<"$handler_types"
! grep -qxF "text/plain=nvim.desktop" "$mimeapps" || fail "picking an editor replaces the old text/plain default"
! grep -qxF "text/x-tex=code.desktop" "$mimeapps" || fail "picking an editor replaces an app chosen for a text type"
grep -qxF "image/png=imv.desktop" "$mimeapps" || fail "picking an editor keeps other types' defaults"
grep -qxF "text/plain=nvim.desktop;" "$mimeapps" || fail "picking an editor leaves added associations alone"
[[ -L $mimeapps ]] || fail "picking an editor keeps a symlinked mimeapps.list a symlink"
[[ -f $test_home/.local/share/applications/reynard-launch-editor.desktop ]] || fail "picking an editor installs the editor handler"
pass "picking an editor opens text files in it from every app"

# The migration keeps a type the user pointed elsewhere themselves, and
# replaces Reynard's own past defaults.
rm -f "$mimeapps"
printf '[Default Applications]\ntext/plain=nvim.desktop\ntext/x-tex=code.desktop\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=reynard-launch-editor.desktop" "$mimeapps" || fail "the migration replaces Neovim, the old default"
grep -qxF "text/x-tex=code.desktop" "$mimeapps" || fail "the migration keeps a type the user chose"
! grep -qxF "text/x-tex=reynard-launch-editor.desktop" "$mimeapps" || fail "the migration doesn't add a second default for a chosen type"
mkdir -p "$test_home/.local/share/applications"
printf '[Default Applications]\ntext/x-java=code.desktop\ntext/x-tcl=nvim.desktop\n' >"$test_home/.local/share/applications/mimeapps.list"
printf '[Default Applications]\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
! grep -q "^text/x-java=" "$mimeapps" || fail "the migration keeps a choice saved in the older list"
grep -qxF "text/x-tcl=reynard-launch-editor.desktop" "$mimeapps" || fail "the migration replaces Neovim saved in the older list"
rm -f "$test_home/.local/share/applications/mimeapps.list"
pass "the migration keeps the user's own choices"

# Values are ;-separated lists and keys may have spaces around "=", as GLib
# writes and reads them; a choice in ~/.config outranks the older list's.
printf '[Default Applications]\ntext/x-java=code.desktop\n' >"$test_home/.local/share/applications/mimeapps.list"
printf '[Default Applications]\ntext/plain=nvim.desktop;\ntext/xml = code.desktop;\ntext/x-java=reynard-launch-editor.desktop\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=reynard-launch-editor.desktop" "$mimeapps" || fail "the migration reads a ;-ended old default as Reynard's"
! grep -qxF "text/plain=nvim.desktop;" "$mimeapps" || fail "the migration replaces a ;-ended old default"
grep -qxF "text/xml = code.desktop;" "$mimeapps" || fail "the migration keeps a spaced choice"
! grep -qxF "text/xml=reynard-launch-editor.desktop" "$mimeapps" || fail "the migration adds nothing above a spaced choice"
grep -qxF "text/x-java=reynard-launch-editor.desktop" "$mimeapps" || fail "a choice in ~/.config outranks the older list's"
reynard-default-editor vim
grep -qxF "text/xml=reynard-launch-editor.desktop" "$mimeapps" || fail "picking an editor replaces a spaced line"
[[ $(grep -c "^text/xml *=" "$mimeapps") == 1 ]] || fail "picking an editor leaves one text/xml line"
rm -f "$test_home/.local/share/applications/mimeapps.list"
pass "the migration reads mimeapps.list the way GLib does"

# A CRLF list with a spaced header: one defaults section, and the user's
# choice in it kept.
printf ' [Default Applications] \r\ntext/plain=code.desktop;\r\ntext/xml=nvim.desktop\r\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
[[ $(grep -c "Default Applications" "$mimeapps") == 1 ]] || fail "a CRLF list keeps one defaults section"
grep -q "^text/plain=code.desktop;" "$mimeapps" || fail "a CRLF list keeps the user's choice"
! grep -qx "text/plain=reynard-launch-editor.desktop" "$mimeapps" || fail "a CRLF list gets no handler line over a choice"
grep -qx "text/xml=reynard-launch-editor.desktop" "$mimeapps" || fail "a CRLF list's old default moves to the handler"
! grep -q "^text/xml=nvim.desktop" "$mimeapps" || fail "a CRLF list's old default line is replaced"
pass "the migration reads CRLF lists and spaced headers"

# A type set twice is whatever its last line says, as GLib reads it.
printf '[Default Applications]\ntext/plain=code.desktop\ntext/plain=nvim.desktop\ntext/css=nvim.desktop\ntext/css=code.desktop\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=reynard-launch-editor.desktop" "$mimeapps" || fail "a type whose last line is the old default moves to the handler"
! grep -q "^text/plain=code.desktop" "$mimeapps" || fail "an earlier line of a type doesn't count as a choice"
grep -qxF "text/css=code.desktop" "$mimeapps" || fail "a type whose last line is a choice keeps it"
! grep -qxF "text/css=reynard-launch-editor.desktop" "$mimeapps" || fail "a chosen type gets no handler line"
pass "the migration reads a repeated type by its last line"

# A type and its alias are one type: a choice under either name holds both.
printf '[Default Applications]\napplication/xml=code.desktop\napplication/yaml=nvim.desktop\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "application/xml=code.desktop" "$mimeapps" || fail "a choice for a type is kept"
! grep -qxF "text/xml=reynard-launch-editor.desktop" "$mimeapps" || fail "its alias gets no handler line over the choice"
grep -qxF "application/x-yaml=reynard-launch-editor.desktop" "$mimeapps" || fail "an old default under an alias moves to the handler"
! grep -q "^application/yaml=nvim.desktop" "$mimeapps" || fail "the old default's alias line is replaced"
pass "the migration treats a type and its aliases as one"

# Among a type's names, the one listed first decides, as GLib reads it.
printf '[Default Applications]\napplication/xml=code.desktop\ntext/xml=nvim.desktop\n' >"$mimeapps"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "application/xml=code.desktop" "$mimeapps" || fail "the first-listed name's choice is kept"
! grep -qxF "text/xml=reynard-launch-editor.desktop" "$mimeapps" || fail "no handler line over the first-listed choice"
pass "the migration reads a type's names in the order GLib does"

# The desktop's own list is read first: picking an editor clears its text
# types and keeps the rest, while the migration leaves it alone.
desktop_list="$test_home/.config/hyprland-mimeapps.list"
printf '[Default Applications]\nx-scheme-handler/https=reynard-browser.desktop\ntext/plain=code.desktop\n' >"$desktop_list"
reynard-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=code.desktop" "$desktop_list" || fail "the migration leaves the desktop's own list alone"
reynard-default-editor vim
! grep -q "^text/plain" "$desktop_list" || fail "picking an editor clears a text type from the desktop's own list"
grep -qxF "x-scheme-handler/https=reynard-browser.desktop" "$desktop_list" || fail "picking an editor keeps the desktop list's other lines"
rm -f "$desktop_list"
ln -s "$mimeapps" "$desktop_list"
reynard-default-editor vim
grep -qxF "text/plain=reynard-launch-editor.desktop" "$mimeapps" || fail "a desktop list linked to mimeapps.list keeps the handler"
rm -f "$desktop_list"
printf '[Default Applications]\ntext/x-sh=code.desktop\n' >"$desktop_list"
reynard-default-editor vim
! grep -q "^text/x-sh" "$desktop_list" || fail "picking an editor clears an alias from the desktop's own list"
rm -f "$desktop_list"
pass "picking an editor wins over the desktop's own list"

# New installs ship the same types pointed at the handler.
shipped=$(sed -n 's/=reynard-launch-editor\.desktop$//p' "$ROOT/default/applications/mimeapps.list" | sort)
[[ $shipped == $(sort <<<"$handler_types") ]] || fail "the shipped mimeapps.list points the handler's types at it"
pass "new installs open text files in the default editor"

previous_editor=$(<"$test_home/.local/state/reynard/defaults/editor")
rm -f "$installed_dir/vim"
if REYNARD_TEST_INSTALL_FAIL=true reynard-default-editor --install vim >"$test_tmp/install-failure" 2>&1; then
  fail "failed default installation returns an error"
fi
[[ $(<"$test_home/.local/state/reynard/defaults/editor") == "$previous_editor" ]] ||
  fail "failed installation preserves the stored default"
[[ $(reynard-default-editor) == "nvim" ]] ||
  fail "a removed default editor reports the fallback it launches"
pass "failed installation preserves the current default"

# Fast-path default terminal query answers directly from xdg-terminals.list
# without invoking xdg-terminal-exec, and falls back when a desktop-specific
# list is present.
cat >"$mock_bin/xdg-terminal-exec" <<SH
#!/bin/bash
printf 'called\n' >>"$test_tmp/xdg-term-calls"
printf 'foot.desktop\n'
SH
printf '#!/bin/bash\nexit 0\n' >"$mock_bin/kitty"
chmod +x "$mock_bin/xdg-terminal-exec" "$mock_bin/kitty"
printf '# comment\nkitty.desktop\n' >"$test_home/.config/xdg-terminals.list"
: >"$test_tmp/xdg-term-calls"
[[ $(XDG_CURRENT_DESKTOP=Hyprland reynard-default-terminal) == "kitty" ]] ||
  fail "default terminal fast path reads kitty from xdg-terminals.list"
[[ ! -s $test_tmp/xdg-term-calls ]] ||
  fail "default terminal fast path avoids spawning xdg-terminal-exec"
printf 'custom.desktop\n' >"$test_home/.config/hyprland-xdg-terminals.list"
[[ $(XDG_CURRENT_DESKTOP=Hyprland reynard-default-terminal) == "foot" ]] ||
  fail "default terminal falls back to xdg-terminal-exec for desktop-specific lists"
[[ -s $test_tmp/xdg-term-calls ]] ||
  fail "default terminal invokes xdg-terminal-exec when a desktop-specific list exists"
rm -f "$test_home/.config/hyprland-xdg-terminals.list"
pass "default terminal fast path answers standard configs and falls back cleanly"

t12_bin="$test_tmp/t12-bin"
t12_log="$test_tmp/t12-launch-log"
mkdir -p "$t12_bin" "$test_tmp/system/applications" "$test_tmp/system/xdg-terminal-exec"

cat >"$t12_bin/uwsm-app" <<'SH'
#!/bin/bash
while (($# > 0)); do
  case "$1" in
    --) shift; break ;;
    -p) shift 2 ;;
    *) shift ;;
  esac
done
printf 'uwsm:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
exec "$@"
SH

cat >"$t12_bin/setsid" <<'SH'
#!/bin/bash
exec "$@"
SH

cat >"$t12_bin/systemd-run" <<'SH'
#!/bin/bash
while (($# > 0)); do
  case "$1" in
    uwsm-app) break ;;
    --) shift; break ;;
    *) shift ;;
  esac
done
exec "$@"
SH

cat >"$t12_bin/reynard-cmd-browser-handoff" <<'SH'
#!/bin/bash
exit 1
SH

cat >"$t12_bin/reynard-cmd-terminal-cwd" <<'SH'
#!/bin/bash
printf '%s\n' "$REYNARD_TEST_CWD"
SH

cat >"$t12_bin/reynard-cmd-present" <<'SH'
#!/bin/bash
[[ -e $REYNARD_TEST_INSTALLED_DIR/$1 ]]
SH

cat >"$t12_bin/stash" <<'SH'
#!/bin/bash
printf 'stash:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/flatpak" <<'SH'
#!/bin/bash
printf 'flatpak:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/nvim" <<'SH'
#!/bin/bash
printf 'nvim:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/plain" <<'SH'
#!/bin/bash
printf 'plain:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/helium" <<'SH'
#!/bin/bash
printf 'helium:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/firefox" <<'SH'
#!/bin/bash
printf 'firefox:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/ghostty" <<'SH'
#!/bin/bash
printf 'ghostty:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

cat >"$t12_bin/xdg-terminal-exec" <<'SH'
#!/bin/bash
printf 'xdg-terminal-exec:%s\n' "$*" >>"$REYNARD_TEST_T12_LOG"
SH

chmod +x "$t12_bin"/*
export REYNARD_TEST_T12_LOG="$t12_log"

test_browser_launches_helium() {
  rm -f "$test_home/.config/mimeapps.list" "$test_home/.config/hyprland-mimeapps.list" "$browser_file" \
    "$test_home/.local/share/applications/helium.desktop"
  cp "$ROOT/default/applications/mimeapps.list" "$test_tmp/system/applications/mimeapps.list"
  printf '[Desktop Entry]\nExec=helium %%U\n' >"$test_tmp/system/applications/helium.desktop"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  [[ $(XDG_CURRENT_DESKTOP=Hyprland reynard-cmd-default-browser) == "helium.desktop" ]] || {
    PATH=$old_path
    fail "test_browser_launches_helium: expected default browser helium.desktop"
  }
  [[ $(XDG_CURRENT_DESKTOP=Hyprland reynard-default-browser) == "helium" ]] || {
    PATH=$old_path
    fail "test_browser_launches_helium: expected reynard-default-browser to report helium"
  }
  XDG_CURRENT_DESKTOP=Hyprland reynard-launch-browser "https://example.com"
  PATH=$old_path
  grep -Fxq 'helium:https://example.com' "$t12_log" ||
    fail "test_browser_launches_helium: expected helium launch" "$(cat "$t12_log")"
  pass "test_browser_launches_helium"
}

test_user_default_browser_wins() {
  rm -f "$test_home/.config/hyprland-mimeapps.list" "$browser_file" \
    "$test_home/.local/share/applications/firefox.desktop" \
    "$test_home/.local/share/applications/helium.desktop"
  cp "$ROOT/default/applications/mimeapps.list" "$test_tmp/system/applications/mimeapps.list"
  printf '[Desktop Entry]\nExec=helium %%U\n' >"$test_tmp/system/applications/helium.desktop"
  printf '[Desktop Entry]\nExec=firefox %%u\n' >"$test_tmp/system/applications/firefox.desktop"
  printf '[Default Applications]\nx-scheme-handler/http=firefox.desktop\nx-scheme-handler/https=firefox.desktop\n' \
    >"$test_home/.config/mimeapps.list"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  [[ $(XDG_CURRENT_DESKTOP=Hyprland reynard-cmd-default-browser) == "firefox.desktop" ]] || {
    PATH=$old_path
    fail "test_user_default_browser_wins: expected firefox.desktop"
  }
  XDG_CURRENT_DESKTOP=Hyprland reynard-launch-browser "https://example.com"
  PATH=$old_path
  grep -Fxq 'firefox:https://example.com' "$t12_log" ||
    fail "test_user_default_browser_wins: expected firefox launch" "$(cat "$t12_log")"
  rm -f "$test_home/.config/mimeapps.list"
  pass "test_user_default_browser_wins"
}

test_files_launches_stash() {
  grep -qxF 'inode/directory=reynard-files.desktop' "$ROOT/default/applications/mimeapps.list" ||
    fail "test_files_launches_stash: mimeapps.list should map directories to reynard-files.desktop"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  reynard-launch-files
  PATH=$old_path
  grep -Fxq 'stash:' "$t12_log" ||
    fail "test_files_launches_stash: expected stash launch" "$(cat "$t12_log")"
  pass "test_files_launches_stash"
}

test_files_cwd_opens_stash_in_dir() {
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  REYNARD_TEST_CWD="$test_tmp/cwd" reynard-launch-files-cwd
  PATH=$old_path
  grep -Fxq "stash:$test_tmp/cwd" "$t12_log" ||
    fail "test_files_cwd_opens_stash_in_dir: expected stash in active cwd" "$(cat "$t12_log")"
  pass "test_files_cwd_opens_stash_in_dir"
}

test_editor_launches_packaged_nvim() {
  rm -f "$test_home/.local/state/reynard/defaults/editor"
  touch "$installed_dir/nvim" "$installed_dir/plain"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  [[ $(reynard-default-editor) == "nvim" ]] || {
    PATH=$old_path
    fail "test_editor_launches_packaged_nvim: expected unconfigured default editor to be nvim"
  }
  reynard-launch-editor --inline "$test_tmp/note.txt"
  PATH=$old_path
  grep -Fxq "nvim:-- $test_tmp/note.txt" "$t12_log" ||
    fail "test_editor_launches_packaged_nvim: expected nvim launch" "$(cat "$t12_log")"
  pass "test_editor_launches_packaged_nvim"
}

test_editor_launches_flatpaks() {
  local old_path=$PATH editor app
  # A cursor command can be its agent's, so Grok Build's Flatpak wins over it.
  touch "$installed_dir/cursor"
  for editor in code:com.visualstudio.code cursor:co.anysphere.cursor rscode:com.rokartur.rscode codium:com.vscodium.codium zed:dev.zed.Zed; do
    app=${editor#*:}
    printf '%s\n' "${editor%%:*}" >"$test_home/.local/state/reynard/defaults/editor"
    rm -f "$installed_dir/code" "$installed_dir/zeditor"
    : >"$t12_log"
    PATH="$t12_bin:$PATH"
    WAYLAND_DISPLAY=wayland-1 reynard-launch-editor --inline "$test_tmp/note.txt"
    PATH=$old_path
    grep -Fxq "flatpak:run $app -- $test_tmp/note.txt" "$t12_log" ||
      fail "test_editor_launches_flatpaks: expected $app to launch" "$(cat "$t12_log")"
  done
  pass "test_editor_launches_flatpaks"
}

test_terminal_launches_ghostty() {
  rm -f "$test_home/.config/xdg-terminals.list" "$test_home/.config/hyprland-xdg-terminals.list"
  cp "$ROOT/default/xdg-terminal-exec/hyprland-xdg-terminals.list" \
    "$test_tmp/system/xdg-terminal-exec/hyprland-xdg-terminals.list"
  grep -qxF 'com.mitchellh.ghostty.desktop' "$test_tmp/system/xdg-terminal-exec/hyprland-xdg-terminals.list" ||
    fail "test_terminal_launches_ghostty: hyprland-xdg-terminals.list should select com.mitchellh.ghostty.desktop"

  local repo_root launch_ghostty desktop_override dbus_override unit_override
  repo_root=$(dirname "$ROOT")
  launch_ghostty="$repo_root/images/system_files/shared/usr/libexec/reynard/launch-ghostty"
  desktop_override="$repo_root/images/system_files/shared/usr/share/applications/com.mitchellh.ghostty.desktop"
  dbus_override="$repo_root/images/system_files/shared/usr/share/dbus-1/services/com.mitchellh.ghostty.service"
  unit_override="$repo_root/images/system_files/shared/usr/share/systemd/user/app-com.mitchellh.ghostty.service"

  [[ -x $launch_ghostty ]] || fail "test_terminal_launches_ghostty: missing executable launch-ghostty"
  [[ -f $desktop_override ]] || fail "test_terminal_launches_ghostty: missing desktop override"
  [[ -f $dbus_override ]] || fail "test_terminal_launches_ghostty: missing D-Bus override"
  [[ -f $unit_override ]] || fail "test_terminal_launches_ghostty: missing systemd user unit override"

  cp "$desktop_override" "$test_tmp/system/applications/com.mitchellh.ghostty.desktop"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  REYNARD_TEST_CWD="$test_tmp/cwd" XDG_CURRENT_DESKTOP=Hyprland reynard-launch-terminal --title=demo
  "$launch_ghostty" --gtk-single-instance=true --title=demo
  PATH=$old_path
  grep -Fxq "xdg-terminal-exec:--dir=$test_tmp/cwd --title=demo" "$t12_log" ||
    fail "test_terminal_launches_ghostty: expected launch-terminal to dispatch via xdg-terminal-exec" "$(cat "$t12_log")"
  grep -Fxq "ghostty:--config-default-files=false --config-file=$ROOT/config/ghostty/config --config-file=?$test_home/.local/state/reynard/current/theme/ghostty.conf --config-file=?$test_home/.local/state/reynard/terminal/ghostty.conf --config-file=?$test_home/.config/ghostty/config --config-file=?$test_home/.config/ghostty/config.ghostty --config-file=?$test_home/.local/state/reynard/toggles/ghostty.conf --gtk-single-instance=true --title=demo" "$t12_log" ||
    fail "test_terminal_launches_ghostty: expected layered ghostty config arguments" "$(cat "$t12_log")"
  pass "test_terminal_launches_ghostty"
}

test_browser_launches_helium
test_user_default_browser_wins
test_files_launches_stash
test_files_cwd_opens_stash_in_dir
test_editor_launches_packaged_nvim
test_editor_launches_flatpaks
test_terminal_launches_ghostty

