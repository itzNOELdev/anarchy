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

cat >"$mock_bin/anarchy-cmd-missing" <<'SH'
#!/bin/bash
[[ ! -e $ANARCHY_TEST_INSTALLED_DIR/$1 ]]
SH

cat >"$mock_bin/anarchy-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$ANARCHY_TEST_TERMINAL_LOG"
SH

cat >"$mock_bin/anarchy-notification-send" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >>"$ANARCHY_TEST_NOTIFICATION_LOG"
SH

cat >"$mock_bin/anarchy-test-setup-call" <<'SH'
#!/bin/bash
printf '%s:%s\n' "${0##*/}" "$*" >>"$ANARCHY_TEST_SETUP_LOG"
[[ ${ANARCHY_TEST_SETUP_FAIL:-} != "${0##*/}" ]]
SH

cat >"$mock_bin/sudo" <<'SH'
#!/bin/bash
printf 'sudo:%s\n' "$*" >>"$ANARCHY_TEST_SETUP_LOG"
[[ ${ANARCHY_TEST_SETUP_FAIL:-} != "sudo" ]]
SH

cat >"$mock_bin/xdg-settings" <<'SH'
#!/bin/bash
case $1 in
get) [[ -f $ANARCHY_TEST_BROWSER_FILE ]] && cat "$ANARCHY_TEST_BROWSER_FILE" ;;
set)
  printf '%s\n' "$3" >"$ANARCHY_TEST_BROWSER_FILE"
  # xdg-settings only answers an entry that is installed, so leave one behind
  # for anarchy-cmd-default-browser to find.
  mkdir -p "$HOME/.local/share/applications"
  printf '[Desktop Entry]\nExec=true %%U\n' >"$HOME/.local/share/applications/$3"
  ;;
esac
SH

cat >"$mock_bin/anarchy-test-installer" <<'SH'
#!/bin/bash
installer=${0##*/}

if [[ $installer == "anarchy-install-browser" && ${ANARCHY_TEST_REAL_BROWSER_INSTALL:-false} == "true" ]]; then
  exec "$ROOT/bin/anarchy-install-browser" "$@"
fi

case $installer in
anarchy-pkg-add|anarchy-pkg-aur-add)
  package=$1
  printf 'pkg:%s\n' "$package" >>"$ANARCHY_TEST_INSTALL_LOG"
  case $package in
  chromium) command=chromium ;;
  firefox) command=firefox ;;
  zen-browser-bin) command=zen-browser ;;
  cursor-bin) command=cursor ;;
  sublime-text-4) command=subl ;;
  vim) command=vim ;;
  neovim) command=nvim ;;
  plain) command=plain ;;
  esac
  ;;
anarchy-install-browser)
  selection=$1
  printf 'browser:%s\n' "$selection" >>"$ANARCHY_TEST_INSTALL_LOG"
  case $selection in
  chromium) command=chromium ;;
  brave) command=brave ;;
  brave-origin) command=brave-origin ;;
  edge) command=microsoft-edge-stable ;;
  firefox) command=firefox ;;
  zen) command=zen-browser ;;
  ladybird) command=ladybird ;;
  esac
  ;;
anarchy-install-terminal)
  command=$1
  printf 'terminal:%s\n' "$command" >>"$ANARCHY_TEST_INSTALL_LOG"
  ;;
anarchy-install-editor-*)
  editor=${installer#anarchy-install-editor-}
  printf 'editor:%s\n' "$editor" >>"$ANARCHY_TEST_INSTALL_LOG"
  case $editor in
  vscode) command=code ;;
  zed) command=zeditor ;;
  helix) command=helix ;;
  emacs) command=emacs ;;
  esac
  ;;
esac

[[ ${ANARCHY_TEST_INSTALL_FAIL:-false} != "true" ]] || exit 1
touch "$ANARCHY_TEST_INSTALLED_DIR/$command"
SH

for installer in \
  anarchy-pkg-add \
  anarchy-pkg-aur-add \
  anarchy-install-browser \
  anarchy-install-terminal \
  anarchy-install-editor-vscode \
  anarchy-install-editor-zed \
  anarchy-install-editor-helix \
  anarchy-install-editor-emacs; do
  ln -s anarchy-test-installer "$mock_bin/$installer"
done
# anarchy-install-camera adds a flag on Intel IPU7 hardware, so the real one
# would make the copied flags file depend on the machine running the test.
for setup_command in \
  anarchy-install-chromium-copy-url \
  anarchy-install-chromium-ytdlp \
  anarchy-install-camera \
  anarchy-theme-set-browser; do
  ln -s anarchy-test-setup-call "$mock_bin/$setup_command"
done

cat >"$mock_bin/anarchy-install-browser-extensions" <<'SH'
#!/bin/bash
if [[ ${1:-} == "--check" ]]; then
  [[ ${ANARCHY_TEST_BROWSER_EXTENSIONS_STALE:-false} != "true" ]]
else
  printf 'anarchy-install-browser-extensions:%s\n' "$*" >>"$ANARCHY_TEST_SETUP_LOG"
fi
SH

chmod +x "$mock_bin"/*

export HOME="$test_home"
# The user's and system's XDG dirs would win over HOME; keep every read and write in the test sandbox.
export XDG_CONFIG_HOME="$test_home/.config" XDG_CONFIG_DIRS="$test_tmp/etc"
export XDG_DATA_HOME="$test_home/.local/share" XDG_DATA_DIRS="$test_tmp/system"
export PATH="$mock_bin:$ROOT/bin:$PATH"
export ANARCHY_PATH="$ROOT"
export ANARCHY_TEST_INSTALLED_DIR="$installed_dir"
export ANARCHY_TEST_INSTALL_LOG="$install_log"
export ANARCHY_TEST_TERMINAL_LOG="$terminal_log"
export ANARCHY_TEST_NOTIFICATION_LOG="$notification_log"
export ANARCHY_TEST_SETUP_LOG="$setup_log"
export ANARCHY_TEST_BROWSER_FILE="$browser_file"

assert_missing_opens_installer() {
  local type=$1
  local selection=$2

  : >"$terminal_log"
  "anarchy-default-$type" "$selection"
  mapfile -d '' -t terminal_args <"$terminal_log"
  [[ ${terminal_args[*]} == "anarchy-default-$type --install $selection" ]] ||
    fail "missing $selection opens its default installer in a terminal"
}

browser_cases=(
  'chromium chromium browser:chromium'
  'brave brave browser:brave'
  'brave-origin brave-origin browser:brave-origin'
  'edge microsoft-edge-stable browser:edge'
  'firefox firefox browser:firefox'
  'zen zen-browser browser:zen'
  'ladybird ladybird browser:ladybird'
)

terminal_cases=(
  'alacritty Alacritty.desktop'
  'foot foot.desktop'
  'ghostty com.mitchellh.ghostty.desktop'
  'kitty kitty.desktop'
)

editor_cases=(
  'plain plain pkg:plain'
  'code code editor:vscode'
  'cursor cursor pkg:cursor-bin'
  'zed zeditor editor:zed'
  'sublime_text subl pkg:sublime-text-4'
  'helix helix editor:helix'
  'vim vim pkg:vim'
  'emacs emacs editor:emacs'
  'nvim nvim pkg:neovim'
)

for entry in "${browser_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  assert_missing_opens_installer browser "$selection"
done
for entry in "${terminal_cases[@]}"; do
  read -r selection desktop_id <<<"$entry"
  assert_missing_opens_installer terminal "$selection"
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
  anarchy-default-browser --install "$selection"
  [[ $(<"$install_log") == "$installer" ]] || fail "$selection uses its browser installer"
  [[ $(anarchy-default-browser) == "$selection" ]] || fail "$selection becomes the default browser after installation"
done
pass "browser defaults install every missing browser before selection"

: >"$install_log"
: >"$setup_log"
rm -f "$installed_dir/chromium"
ANARCHY_TEST_REAL_BROWSER_INSTALL=true anarchy-default-browser --install chromium >/dev/null
[[ $(<"$install_log") == "pkg:chromium" ]] || fail "Chromium browser installer installs the package"
[[ $(anarchy-default-browser) == "chromium" ]] || fail "Chromium becomes the default after its full installer succeeds"
cmp -s "$ROOT/config/chromium-flags.conf" "$test_home/.config/chromium-flags.conf" ||
  fail "Chromium browser installer copies the default flags"
grep -Fxq 'sudo:install -d -m 0755 -o root -g root /etc/chromium' "$setup_log" ||
  fail "Chromium browser installer creates a root-owned Chromium policy parent"
grep -Fxq 'sudo:install -d -m 0755 -o root -g root /etc/chromium/policies' "$setup_log" ||
  fail "Chromium browser installer creates a root-owned Chromium policies parent"
grep -Fxq 'sudo:install -d -m 0755 -o root -g root /etc/chromium/policies/managed' "$setup_log" ||
  fail "Chromium browser installer creates a root-owned managed policy directory"
grep -Fxq 'sudo:find /etc/chromium/policies/managed -mindepth 1 -maxdepth 1 ! -user root -exec rm -rf -- {} +' "$setup_log" ||
  fail "Chromium browser installer drops non-root files from its policy directory"
if grep -E 'groupadd|usermod|anarchy-browser-policy' "$setup_log" >/dev/null; then
  fail "Chromium browser installer does not create a browser-policy group" "$(cat "$setup_log")"
fi
grep -Fxq 'anarchy-install-chromium-copy-url:' "$setup_log" ||
  fail "Chromium browser installer registers the Copy URL host"
grep -Fxq 'anarchy-install-chromium-ytdlp:' "$setup_log" ||
  fail "Chromium browser installer registers the yt-dlp host"
grep -Fxq 'anarchy-theme-set-browser:' "$setup_log" ||
  fail "Chromium browser installer applies the current theme"
pass "Chromium browser installer restores the complete Anarchy setup"

: >"$install_log"
: >"$setup_log"
rm -f "$installed_dir/firefox"
ANARCHY_TEST_REAL_BROWSER_INSTALL=true anarchy-default-browser --install firefox >/dev/null
[[ $(<"$install_log") == "pkg:firefox" ]] || fail "Firefox browser installer installs the package"
[[ $(anarchy-default-browser) == "firefox" ]] || fail "Firefox becomes the default after its full installer succeeds"
grep -Fxq 'sudo:install -d -m 0755 -o root -g root /usr/lib/firefox/distribution' "$setup_log" ||
  fail "Firefox browser installer creates its distribution directory"
grep -Fxq 'sudo:find /usr/lib/firefox/distribution -mindepth 1 -maxdepth 1 ! -user root -exec rm -rf -- {} +' "$setup_log" ||
  fail "Firefox browser installer drops non-root files from its distribution directory"
grep -Fxq "sudo:install -m 644 -o root -g root -T $ROOT/default/firefox/policies.json /usr/lib/firefox/distribution/policies.json" "$setup_log" ||
  fail "Firefox browser installer copies policies.json without following a destination symlink"
[[ -e $installed_dir/firefox ]] || fail "Firefox browser installer marks firefox installed"
pass "Firefox browser installer restores the complete Anarchy setup"

: >"$install_log"
: >"$setup_log"
rm -f "$installed_dir/zen-browser"
ANARCHY_TEST_REAL_BROWSER_INSTALL=true anarchy-default-browser --install zen >/dev/null
[[ $(<"$install_log") == "pkg:zen-browser-bin" ]] || fail "Zen browser installer installs the package"
[[ $(anarchy-default-browser) == "zen" ]] || fail "Zen becomes the default after its full installer succeeds"
grep -Fxq 'sudo:install -d -m 0755 -o root -g root /opt/zen-browser/distribution' "$setup_log" ||
  fail "Zen browser installer creates its distribution directory"
grep -Fxq 'sudo:find /opt/zen-browser/distribution -mindepth 1 -maxdepth 1 ! -user root -exec rm -rf -- {} +' "$setup_log" ||
  fail "Zen browser installer drops non-root files from its distribution directory"
grep -Fxq "sudo:install -m 644 -o root -g root -T $ROOT/default/firefox/policies.json /opt/zen-browser/distribution/policies.json" "$setup_log" ||
  fail "Zen browser installer copies policies.json without following a destination symlink"
[[ -e $installed_dir/zen-browser ]] || fail "Zen browser installer marks zen-browser installed"
pass "Zen browser installer restores the complete Anarchy setup"

anarchy-default-browser zen
rm -f "$installed_dir/chromium"
if ANARCHY_TEST_REAL_BROWSER_INSTALL=true ANARCHY_TEST_INSTALL_FAIL=true \
  anarchy-default-browser --install chromium >"$test_tmp/browser-package-failure" 2>&1; then
  fail "failed Chromium package installation returns an error"
fi
[[ $(anarchy-default-browser) == "zen" ]] || fail "failed Chromium package installation preserves the default browser"
[[ ! -e $installed_dir/chromium ]] || fail "failed Chromium package installation does not mark it installed"
pass "failed Chromium package installation preserves the current default"

if ANARCHY_TEST_REAL_BROWSER_INSTALL=true ANARCHY_TEST_SETUP_FAIL=sudo \
  anarchy-default-browser --install chromium >"$test_tmp/browser-install-failure" 2>&1; then
  fail "failed Chromium setup returns an error"
fi
[[ $(anarchy-default-browser) == "zen" ]] || fail "failed Chromium setup preserves the default browser"
grep -Fq 'Installing Chromium' "$test_tmp/browser-install-failure" ||
  fail "failed Chromium setup keeps progress visible in the terminal"
pass "failed Chromium setup preserves the current default"

for entry in "${terminal_cases[@]}"; do
  read -r selection desktop_id <<<"$entry"
  rm -f "$installed_dir/$selection"
  : >"$install_log"
  anarchy-default-terminal --install "$selection"
  [[ $(<"$install_log") == "terminal:$selection" ]] || fail "$selection uses the terminal installer"
  [[ $(tail -n 1 "$test_home/.config/xdg-terminals.list") == "$desktop_id" ]] ||
    fail "$selection becomes the default terminal after installation"
done
pass "terminal defaults install every missing terminal before selection"

for entry in "${editor_cases[@]}"; do
  read -r selection command installer <<<"$entry"
  rm -f "$installed_dir/$command"
  : >"$install_log"
  anarchy-default-editor --install "$selection"
  [[ $(<"$install_log") == "$installer" ]] || fail "$selection uses its editor installer"
  [[ $(anarchy-default-editor) == "$command" ]] || fail "$selection becomes the default editor after installation"
done
pass "editor defaults install every missing editor before selection"

: >"$install_log"
: >"$terminal_log"
anarchy-default-browser zen
anarchy-default-terminal kitty
anarchy-default-editor nvim
[[ ! -s $install_log && ! -s $terminal_log ]] || fail "installed defaults skip installation"
pass "installed defaults are selected immediately"

# The bundled extensions reach each browser through copies taken at setup that
# go stale when an extension or its id changes. Picking an installed browser
# repairs its own files on the spot; current ones are left alone.
touch "$installed_dir/chromium"
: >"$terminal_log"
: >"$setup_log"
ANARCHY_TEST_BROWSER_EXTENSIONS_STALE=true anarchy-default-browser chromium
[[ ! -s $terminal_log ]] || fail "an installed Chromium with stale extensions repairs them without a terminal"
grep -Fxq 'anarchy-install-browser-extensions:chromium' "$setup_log" ||
  fail "an installed Chromium with stale extensions reinstalls them"
[[ $(anarchy-default-browser) == "chromium" ]] || fail "Chromium becomes the default after its extensions are repaired"
: >"$setup_log"
anarchy-default-browser chromium
[[ ! -s $terminal_log && ! -s $setup_log ]] || fail "an installed browser with current extensions is selected immediately"
pass "picking a Chromium-based browser repairs its bundled extensions when they are stale"

# Picking an editor points every text type at the editor handler in the
# user's mimeapps.list, replacing what was there and keeping everything else.
mimeapps="$test_home/.config/mimeapps.list"
dotfiles_list="$test_tmp/dotfiles-mimeapps.list"
printf '[Added Associations]\ntext/plain=nvim.desktop;\n\n[Default Applications]\nimage/png=omaview.desktop\ntext/plain=nvim.desktop\ntext/x-tex=code.desktop\n' >"$dotfiles_list"
ln -sf "$dotfiles_list" "$mimeapps"
anarchy-default-editor vim
handler_types=$(sed -n 's/^MimeType=//p' "$ROOT/applications/anarchy-launch-editor.desktop" | tr ';' '\n' | sed '/^$/d')
while read -r type; do
  [[ $(grep -cxF "$type=anarchy-launch-editor.desktop" "$mimeapps") == 1 ]] || fail "picking an editor points $type at the editor handler once"
done <<<"$handler_types"
! grep -qxF "text/plain=nvim.desktop" "$mimeapps" || fail "picking an editor replaces the old text/plain default"
! grep -qxF "text/x-tex=code.desktop" "$mimeapps" || fail "picking an editor replaces an app chosen for a text type"
grep -qxF "image/png=omaview.desktop" "$mimeapps" || fail "picking an editor keeps other types' defaults"
grep -qxF "text/plain=nvim.desktop;" "$mimeapps" || fail "picking an editor leaves added associations alone"
[[ -L $mimeapps ]] || fail "picking an editor keeps a symlinked mimeapps.list a symlink"
[[ -f $test_home/.local/share/applications/anarchy-launch-editor.desktop ]] || fail "picking an editor installs the editor handler"
pass "picking an editor opens text files in it from every app"

# The migration keeps a type the user pointed elsewhere themselves, and
# replaces Anarchy's own past defaults.
rm -f "$mimeapps"
printf '[Default Applications]\ntext/plain=nvim.desktop\ntext/xml=plain.desktop\ntext/x-tex=code.desktop\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration replaces Neovim, the old default"
grep -qxF "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration replaces Plain, the newer default"
grep -qxF "text/x-tex=code.desktop" "$mimeapps" || fail "the migration keeps a type the user chose"
! grep -qxF "text/x-tex=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration doesn't add a second default for a chosen type"
mkdir -p "$test_home/.local/share/applications"
printf '[Default Applications]\ntext/x-java=code.desktop\ntext/x-tcl=nvim.desktop\n' >"$test_home/.local/share/applications/mimeapps.list"
printf '[Default Applications]\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
! grep -q "^text/x-java=" "$mimeapps" || fail "the migration keeps a choice saved in the older list"
grep -qxF "text/x-tcl=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration replaces Neovim saved in the older list"
rm -f "$test_home/.local/share/applications/mimeapps.list"
pass "the migration keeps the user's own choices"

# Values are ;-separated lists and keys may have spaces around "=", as GLib
# writes and reads them; a choice in ~/.config outranks the older list's.
printf '[Default Applications]\ntext/x-java=code.desktop\n' >"$test_home/.local/share/applications/mimeapps.list"
printf '[Default Applications]\ntext/plain=nvim.desktop;\ntext/xml = code.desktop;\ntext/x-java=anarchy-launch-editor.desktop\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration reads a ;-ended old default as Anarchy's"
! grep -qxF "text/plain=nvim.desktop;" "$mimeapps" || fail "the migration replaces a ;-ended old default"
grep -qxF "text/xml = code.desktop;" "$mimeapps" || fail "the migration keeps a spaced choice"
! grep -qxF "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "the migration adds nothing above a spaced choice"
grep -qxF "text/x-java=anarchy-launch-editor.desktop" "$mimeapps" || fail "a choice in ~/.config outranks the older list's"
anarchy-default-editor vim
grep -qxF "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "picking an editor replaces a spaced line"
[[ $(grep -c "^text/xml *=" "$mimeapps") == 1 ]] || fail "picking an editor leaves one text/xml line"
rm -f "$test_home/.local/share/applications/mimeapps.list"
pass "the migration reads mimeapps.list the way GLib does"

# A CRLF list with a spaced header: one defaults section, and the user's
# choice in it kept.
printf ' [Default Applications] \r\ntext/plain=code.desktop;\r\ntext/xml=nvim.desktop\r\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
[[ $(grep -c "Default Applications" "$mimeapps") == 1 ]] || fail "a CRLF list keeps one defaults section"
grep -q "^text/plain=code.desktop;" "$mimeapps" || fail "a CRLF list keeps the user's choice"
! grep -qx "text/plain=anarchy-launch-editor.desktop" "$mimeapps" || fail "a CRLF list gets no handler line over a choice"
grep -qx "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "a CRLF list's old default moves to the handler"
! grep -q "^text/xml=nvim.desktop" "$mimeapps" || fail "a CRLF list's old default line is replaced"
pass "the migration reads CRLF lists and spaced headers"

# A type set twice is whatever its last line says, as GLib reads it.
printf '[Default Applications]\ntext/plain=code.desktop\ntext/plain=nvim.desktop\ntext/css=nvim.desktop\ntext/css=code.desktop\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=anarchy-launch-editor.desktop" "$mimeapps" || fail "a type whose last line is the old default moves to the handler"
! grep -q "^text/plain=code.desktop" "$mimeapps" || fail "an earlier line of a type doesn't count as a choice"
grep -qxF "text/css=code.desktop" "$mimeapps" || fail "a type whose last line is a choice keeps it"
! grep -qxF "text/css=anarchy-launch-editor.desktop" "$mimeapps" || fail "a chosen type gets no handler line"
pass "the migration reads a repeated type by its last line"

# A type and its alias are one type: a choice under either name holds both.
printf '[Default Applications]\napplication/xml=code.desktop\napplication/yaml=nvim.desktop\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "application/xml=code.desktop" "$mimeapps" || fail "a choice for a type is kept"
! grep -qxF "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "its alias gets no handler line over the choice"
grep -qxF "application/x-yaml=anarchy-launch-editor.desktop" "$mimeapps" || fail "an old default under an alias moves to the handler"
! grep -q "^application/yaml=nvim.desktop" "$mimeapps" || fail "the old default's alias line is replaced"
pass "the migration treats a type and its aliases as one"

# Among a type's names, the one listed first decides, as GLib reads it.
printf '[Default Applications]\napplication/xml=code.desktop\ntext/xml=plain.desktop\n' >"$mimeapps"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "application/xml=code.desktop" "$mimeapps" || fail "the first-listed name's choice is kept"
! grep -qxF "text/xml=anarchy-launch-editor.desktop" "$mimeapps" || fail "no handler line over the first-listed choice"
pass "the migration reads a type's names in the order GLib does"

# The desktop's own list is read first: picking an editor clears its text
# types and keeps the rest, while the migration leaves it alone.
desktop_list="$test_home/.config/hyprland-mimeapps.list"
printf '[Default Applications]\nx-scheme-handler/https=anarchy-browser.desktop\ntext/plain=code.desktop\n' >"$desktop_list"
anarchy-cmd-editor-mimetypes --unless-chosen
grep -qxF "text/plain=code.desktop" "$desktop_list" || fail "the migration leaves the desktop's own list alone"
anarchy-default-editor vim
! grep -q "^text/plain" "$desktop_list" || fail "picking an editor clears a text type from the desktop's own list"
grep -qxF "x-scheme-handler/https=anarchy-browser.desktop" "$desktop_list" || fail "picking an editor keeps the desktop list's other lines"
rm -f "$desktop_list"
ln -s "$mimeapps" "$desktop_list"
anarchy-default-editor vim
grep -qxF "text/plain=anarchy-launch-editor.desktop" "$mimeapps" || fail "a desktop list linked to mimeapps.list keeps the handler"
rm -f "$desktop_list"
printf '[Default Applications]\ntext/x-sh=code.desktop\n' >"$desktop_list"
anarchy-default-editor vim
! grep -q "^text/x-sh" "$desktop_list" || fail "picking an editor clears an alias from the desktop's own list"
rm -f "$desktop_list"
pass "picking an editor wins over the desktop's own list"

# New installs ship the same types pointed at the handler.
shipped=$(sed -n 's/=anarchy-launch-editor\.desktop$//p' "$ROOT/default/applications/mimeapps.list" | sort)
[[ $shipped == $(sort <<<"$handler_types") ]] || fail "the shipped mimeapps.list points the handler's types at it"
pass "new installs open text files in the default editor"

previous_editor=$(anarchy-default-editor)
rm -f "$installed_dir/vim"
if ANARCHY_TEST_INSTALL_FAIL=true anarchy-default-editor --install vim >"$test_tmp/install-failure" 2>&1; then
  fail "failed default installation returns an error"
fi
[[ $(anarchy-default-editor) == "$previous_editor" ]] || fail "failed installation preserves the default"
pass "failed installation preserves the current default"

# Fast-path default terminal query answers directly from xdg-terminals.list
# without invoking xdg-terminal-exec, and falls back when a desktop-specific
# list is present.
cat >"$mock_bin/xdg-terminal-exec" <<SH
#!/bin/bash
printf 'called\n' >>"$test_tmp/xdg-term-calls"
printf 'Alacritty.desktop\n'
SH
printf '#!/bin/bash\nexit 0\n' >"$mock_bin/kitty"
chmod +x "$mock_bin/xdg-terminal-exec" "$mock_bin/kitty"
printf '# comment\nkitty.desktop\n' >"$test_home/.config/xdg-terminals.list"
: >"$test_tmp/xdg-term-calls"
[[ $(XDG_CURRENT_DESKTOP=Hyprland anarchy-default-terminal) == "kitty" ]] ||
  fail "default terminal fast path reads kitty from xdg-terminals.list"
[[ ! -s $test_tmp/xdg-term-calls ]] ||
  fail "default terminal fast path avoids spawning xdg-terminal-exec"
printf 'custom.desktop\n' >"$test_home/.config/hyprland-xdg-terminals.list"
[[ $(XDG_CURRENT_DESKTOP=Hyprland anarchy-default-terminal) == "alacritty" ]] ||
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
printf 'uwsm:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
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

cat >"$t12_bin/anarchy-cmd-browser-handoff" <<'SH'
#!/bin/bash
exit 1
SH

cat >"$t12_bin/anarchy-cmd-terminal-cwd" <<'SH'
#!/bin/bash
printf '%s\n' "$ANARCHY_TEST_CWD"
SH

cat >"$t12_bin/anarchy-cmd-present" <<'SH'
#!/bin/bash
[[ -e $ANARCHY_TEST_INSTALLED_DIR/$1 ]]
SH

cat >"$t12_bin/stash" <<'SH'
#!/bin/bash
printf 'stash:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/nvim" <<'SH'
#!/bin/bash
printf 'nvim:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/plain" <<'SH'
#!/bin/bash
printf 'plain:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/helium" <<'SH'
#!/bin/bash
printf 'helium:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/firefox" <<'SH'
#!/bin/bash
printf 'firefox:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/ghostty" <<'SH'
#!/bin/bash
printf 'ghostty:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

cat >"$t12_bin/xdg-terminal-exec" <<'SH'
#!/bin/bash
printf 'xdg-terminal-exec:%s\n' "$*" >>"$ANARCHY_TEST_T12_LOG"
SH

chmod +x "$t12_bin"/*
export ANARCHY_TEST_T12_LOG="$t12_log"

test_browser_launches_helium() {
  rm -f "$test_home/.config/mimeapps.list" "$test_home/.config/hyprland-mimeapps.list" "$browser_file" \
    "$test_home/.local/share/applications/helium.desktop"
  cp "$ROOT/default/applications/mimeapps.list" "$test_tmp/system/applications/mimeapps.list"
  printf '[Desktop Entry]\nExec=helium %%U\n' >"$test_tmp/system/applications/helium.desktop"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  [[ $(XDG_CURRENT_DESKTOP=Hyprland anarchy-cmd-default-browser) == "helium.desktop" ]] || {
    PATH=$old_path
    fail "test_browser_launches_helium: expected default browser helium.desktop"
  }
  [[ $(XDG_CURRENT_DESKTOP=Hyprland anarchy-default-browser) == "helium" ]] || {
    PATH=$old_path
    fail "test_browser_launches_helium: expected anarchy-default-browser to report helium"
  }
  XDG_CURRENT_DESKTOP=Hyprland anarchy-launch-browser "https://example.com"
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
  [[ $(XDG_CURRENT_DESKTOP=Hyprland anarchy-cmd-default-browser) == "firefox.desktop" ]] || {
    PATH=$old_path
    fail "test_user_default_browser_wins: expected firefox.desktop"
  }
  XDG_CURRENT_DESKTOP=Hyprland anarchy-launch-browser "https://example.com"
  PATH=$old_path
  grep -Fxq 'firefox:https://example.com' "$t12_log" ||
    fail "test_user_default_browser_wins: expected firefox launch" "$(cat "$t12_log")"
  rm -f "$test_home/.config/mimeapps.list"
  pass "test_user_default_browser_wins"
}

test_files_launches_stash() {
  grep -qxF 'inode/directory=stash.desktop' "$ROOT/default/applications/mimeapps.list" ||
    fail "test_files_launches_stash: mimeapps.list should map directories to stash.desktop"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  anarchy-launch-files
  PATH=$old_path
  grep -Fxq 'stash:' "$t12_log" ||
    fail "test_files_launches_stash: expected stash launch" "$(cat "$t12_log")"
  pass "test_files_launches_stash"
}

test_files_cwd_opens_stash_in_dir() {
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  ANARCHY_TEST_CWD="$test_tmp/cwd" anarchy-launch-files-cwd
  PATH=$old_path
  grep -Fxq "stash:$test_tmp/cwd" "$t12_log" ||
    fail "test_files_cwd_opens_stash_in_dir: expected stash in active cwd" "$(cat "$t12_log")"
  pass "test_files_cwd_opens_stash_in_dir"
}

test_editor_launches_packaged_nvim() {
  rm -f "$test_home/.local/state/anarchy/defaults/editor"
  touch "$installed_dir/nvim" "$installed_dir/plain"
  : >"$t12_log"
  local old_path=$PATH
  PATH="$t12_bin:$PATH"
  [[ $(anarchy-default-editor) == "nvim" ]] || {
    PATH=$old_path
    fail "test_editor_launches_packaged_nvim: expected unconfigured default editor to be nvim"
  }
  anarchy-launch-editor --inline "$test_tmp/note.txt"
  PATH=$old_path
  grep -Fxq "nvim:-- $test_tmp/note.txt" "$t12_log" ||
    fail "test_editor_launches_packaged_nvim: expected nvim launch" "$(cat "$t12_log")"
  pass "test_editor_launches_packaged_nvim"
}

test_terminal_launches_ghostty() {
  rm -f "$test_home/.config/xdg-terminals.list" "$test_home/.config/hyprland-xdg-terminals.list"
  cp "$ROOT/default/xdg-terminal-exec/hyprland-xdg-terminals.list" \
    "$test_tmp/system/xdg-terminal-exec/hyprland-xdg-terminals.list"
  grep -qxF 'com.mitchellh.ghostty.desktop' "$test_tmp/system/xdg-terminal-exec/hyprland-xdg-terminals.list" ||
    fail "test_terminal_launches_ghostty: hyprland-xdg-terminals.list should select com.mitchellh.ghostty.desktop"

  local repo_root launch_ghostty desktop_override dbus_override unit_override
  repo_root=$(dirname "$ROOT")
  launch_ghostty="$repo_root/images/system_files/shared/usr/libexec/anarchy/launch-ghostty"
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
  ANARCHY_TEST_CWD="$test_tmp/cwd" XDG_CURRENT_DESKTOP=Hyprland anarchy-launch-terminal --title=demo
  "$launch_ghostty" --gtk-single-instance=true --title=demo
  PATH=$old_path
  grep -Fxq "xdg-terminal-exec:--dir=$test_tmp/cwd --title=demo" "$t12_log" ||
    fail "test_terminal_launches_ghostty: expected launch-terminal to dispatch via xdg-terminal-exec" "$(cat "$t12_log")"
  grep -Fxq "ghostty:--config-default-files=false --config-file=$ROOT/config/ghostty/config --config-file=?$test_home/.local/state/anarchy/current/theme/ghostty.conf --config-file=?$test_home/.config/ghostty/config --config-file=?$test_home/.config/ghostty/config.ghostty --gtk-single-instance=true --title=demo" "$t12_log" ||
    fail "test_terminal_launches_ghostty: expected layered ghostty config arguments" "$(cat "$t12_log")"
  pass "test_terminal_launches_ghostty"
}

test_browser_launches_helium
test_user_default_browser_wins
test_files_launches_stash
test_files_cwd_opens_stash_in_dir
test_editor_launches_packaged_nvim
test_terminal_launches_ghostty

