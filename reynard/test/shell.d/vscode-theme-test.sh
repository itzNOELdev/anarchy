#!/bin/bash

source "$(dirname "$0")/base-test.sh"

TEST_HOME=$(mktemp -d)
trap 'rm -rf "$TEST_HOME"' EXIT

FAKE_BIN="$TEST_HOME/bin"
CURRENT_THEME="$TEST_HOME/.local/state/reynard/current/theme"
mkdir -p "$FAKE_BIN" "$CURRENT_THEME"

cat >"$FAKE_BIN/reynard-cmd-present" <<'EOF'
#!/bin/bash
printf '%s\n' "$1" >>"$EDITOR_PROBE_LOG"
exit 1
EOF

cat >"$FAKE_BIN/reynard-toggle-enabled" <<'EOF'
#!/bin/bash
exit 1
EOF

cat >"$FAKE_BIN/cursor" <<'EOF'
#!/bin/bash
touch "$CURSOR_SHIM_CALLED"
exit 1
EOF

chmod +x "$FAKE_BIN"/*
printf '{"name":"Hackerman","extension":"akamud.vscode-theme-onedark"}\n' >"$CURRENT_THEME/vscode.json"

EDITOR_PROBE_LOG="$TEST_HOME/editor-probes.log" \
  CURSOR_SHIM_CALLED="$TEST_HOME/cursor-shim-called" \
  PATH="$FAKE_BIN:$ROOT/bin:$PATH" \
  HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode"

[[ ! -e $TEST_HOME/cursor-shim-called ]] || fail "VS Code theme sync ignores a PATH-provided Cursor Agent shim"
[[ ! -e $TEST_HOME/.config/Cursor/User/settings.json ]] || fail "VS Code theme sync skips Cursor when no Cursor executable is available"
pass "VS Code theme sync leaves an uninstalled Cursor alone"

# Whether the theme's extension is installed comes from the editor's extension
# registry, so a theme switch doesn't boot Electron for --list-extensions.
EDITOR_BIN="$TEST_HOME/editor-bin"
EXTENSIONS="$TEST_HOME/.vscode/extensions"
EDITOR_LOG="$TEST_HOME/editor.log"
mkdir -p "$EDITOR_BIN"

cat >"$EDITOR_BIN/reynard-cmd-present" <<'EOF'
#!/bin/bash
[[ $1 == "code" ]]
EOF

cat >"$EDITOR_BIN/reynard-toggle-enabled" <<'EOF'
#!/bin/bash
exit 1
EOF

cat >"$EDITOR_BIN/code" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$EDITOR_LOG"
[[ $1 == "--list-extensions" ]] && printf '%s\n' "$LISTED_EXTENSIONS"
exit 0
EOF

chmod +x "$EDITOR_BIN"/*
printf '{"name":"Hackerman","extension":"Bjarne.hackerman-reynard"}\n' >"$CURRENT_THEME/vscode.json"

run_vscode_sync() {
  rm -f "$EDITOR_LOG"
  EDITOR_LOG="$EDITOR_LOG" \
    LISTED_EXTENSIONS="${LISTED_EXTENSIONS:-}" \
    PATH="$EDITOR_BIN:$ROOT/bin:$PATH" \
    HOME="$TEST_HOME" \
    "$ROOT/bin/reynard-theme-set-vscode"
}

editor_calls() {
  [[ -f $EDITOR_LOG ]] && cat "$EDITOR_LOG"
}

mkdir -p "$EXTENSIONS/bjarne.hackerman-reynard-1.0.0"
printf '[{"identifier":{"id":"bjarne.hackerman-reynard"},"version":"1.0.0","relativeLocation":"bjarne.hackerman-reynard-1.0.0"}]\n' >"$EXTENSIONS/extensions.json"
run_vscode_sync
[[ -z $(editor_calls) ]] || fail "VS Code theme sync finds a registered extension without starting the editor" "$(editor_calls)"
grep -q '"workbench.colorTheme": "Hackerman"' "$TEST_HOME/.config/Code/User/settings.json" || fail "VS Code theme sync selects the theme of a registered extension"
pass "VS Code theme sync finds a registered extension without starting the editor"

printf '{"bjarne.hackerman-reynard-1.0.0":true}\n' >"$EXTENSIONS/.obsolete"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-reynard" ]] || fail "VS Code theme sync reinstalls an extension marked obsolete" "$(editor_calls)"
rm -f "$EXTENSIONS/.obsolete"
pass "VS Code theme sync reinstalls an extension marked obsolete"

rm -rf "$EXTENSIONS/bjarne.hackerman-reynard-1.0.0"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-reynard" ]] || fail "VS Code theme sync reinstalls a registered extension whose directory is gone" "$(editor_calls)"
pass "VS Code theme sync reinstalls a registered extension whose directory is gone"

printf '[]\n' >"$EXTENSIONS/extensions.json"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-reynard" ]] || fail "VS Code theme sync installs an unregistered extension" "$(editor_calls)"
pass "VS Code theme sync installs an unregistered extension"

rm -f "$EXTENSIONS/extensions.json"
LISTED_EXTENSIONS="bjarne.hackerman-reynard" run_vscode_sync
[[ $(editor_calls) == "--list-extensions" ]] || fail "VS Code theme sync asks the editor when it has no extension registry" "$(editor_calls)"
pass "VS Code theme sync asks the editor when it has no extension registry"

# reynard-theme-set reports a retint that exits non-zero, so skipping an
# editor by its toggle must still succeed.
SKIP_BIN="$TEST_HOME/skip-bin"
mkdir -p "$SKIP_BIN"
cat >"$SKIP_BIN/reynard-toggle-enabled" <<'EOF2'
#!/bin/bash
[[ $1 == "skip-cursor-theme-changes" ]]
EOF2
chmod +x "$SKIP_BIN/reynard-toggle-enabled"
EDITOR_PROBE_LOG="$TEST_HOME/editor-probes.log" PATH="$SKIP_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode" || fail "VS Code theme sync succeeds when the last editor is skipped by its toggle"
pass "VS Code theme sync succeeds when the last editor is skipped by its toggle"

# With no native `code` command, the Flatpak build gets themed inside its
# sandbox and keeps the keyring backend in its own argv.json.
FLATPAK_BIN="$TEST_HOME/flatpak-bin"
mkdir -p "$FLATPAK_BIN"
cat >"$FLATPAK_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
exit 1
EOF3
cat >"$FLATPAK_BIN/reynard-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
printf '#!/bin/bash\n' >"$FLATPAK_BIN/flatpak"
mkdir -p "$TEST_HOME/.local/share/flatpak/app/com.visualstudio.code/current"
chmod +x "$FLATPAK_BIN"/*
PATH="$FLATPAK_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode"
SANDBOX="$TEST_HOME/.var/app/com.visualstudio.code"
grep -q '"workbench.colorTheme"' "$SANDBOX/config/Code/User/settings.json" ||
  fail "Flatpak VS Code gets the theme inside its sandbox"
grep -q '"password-store"' "$SANDBOX/.vscode/argv.json" ||
  fail "Flatpak VS Code gets its keyring runtime argument inside its sandbox"
pass "VS Code theme sync handles the Flatpak build"

# Cursor's Flatpak keeps its settings in its sandbox and its extensions in the
# home folder, and comes before a cursor command, which can be its agent's.
CURSOR_BIN="$TEST_HOME/cursor-bin"
CURSOR_CALLS="$TEST_HOME/cursor-calls"
mkdir -p "$CURSOR_BIN"
cat >"$CURSOR_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
[[ $1 == "cursor" ]]
EOF3
cat >"$CURSOR_BIN/reynard-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
cat >"$CURSOR_BIN/flatpak" <<EOF3
#!/bin/bash
printf '%s\n' "\$*" >>"$CURSOR_CALLS"
EOF3
rm -r "$TEST_HOME/.local/share/flatpak/app"
mkdir -p "$TEST_HOME/.local/share/flatpak/app/co.anysphere.cursor/current"
chmod +x "$CURSOR_BIN"/*
PATH="$CURSOR_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode"
grep -q '"workbench.colorTheme": "Hackerman"' "$TEST_HOME/.var/app/co.anysphere.cursor/config/Cursor/User/settings.json" ||
  fail "Flatpak Cursor gets the theme inside its sandbox"
grep -Fxq -- "run --command=/app/extra/cursor/bin/cursor co.anysphere.cursor --install-extension Bjarne.hackerman-reynard" "$CURSOR_CALLS" ||
  fail "Flatpak Cursor gets its theme extension" "$(cat "$CURSOR_CALLS" 2>/dev/null)"
[[ ! -e $TEST_HOME/.config/Cursor ]] || fail "Flatpak Cursor comes before a cursor command"
pass "VS Code theme sync handles the Flatpak Cursor"

# RSCode installs from Open VSX, so a theme whose extension isn't there gets the
# generated one instead.
RSCODE_BIN="$TEST_HOME/rscode-bin"
RSCODE_CALLS="$TEST_HOME/rscode-calls"
mkdir -p "$RSCODE_BIN" "$TEST_HOME/.rscode/extensions"
cp "$CURSOR_BIN/reynard-toggle-enabled" "$RSCODE_BIN/"
printf '#!/bin/bash\nexit 1\n' >"$RSCODE_BIN/reynard-cmd-present"
cat >"$RSCODE_BIN/flatpak" <<EOF3
#!/bin/bash
printf '%s\n' "\$*" >>"$RSCODE_CALLS"
[[ -n \${ON_OPEN_VSX:-} ]] || exit 1
mkdir -p "$TEST_HOME/.rscode/extensions/hackerman"
printf '[{"identifier":{"id":"%s"},"relativeLocation":"hackerman"}]' "\${@: -1}" >"$TEST_HOME/.rscode/extensions/extensions.json"
EOF3
chmod +x "$RSCODE_BIN"/*
rm -r "$TEST_HOME/.local/share/flatpak/app"
mkdir -p "$TEST_HOME/.local/share/flatpak/app/com.rokartur.rscode/current"
printf '{"type":"dark"}\n' >"$CURRENT_THEME/vscode-theme.json"
rscode_theme() {
  printf '[]' >"$TEST_HOME/.rscode/extensions/extensions.json"
  PATH="$RSCODE_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" "$ROOT/bin/reynard-theme-set-vscode"
  grep -o '"workbench.colorTheme": "[^"]*"' "$TEST_HOME/.rscode/User/settings.json"
}
[[ $(ON_OPEN_VSX=1 rscode_theme) == *'"Hackerman"' ]] || fail "RSCode takes a theme's own extension from Open VSX"
[[ $(rscode_theme) == *'"Reynard"' ]] || fail "RSCode falls back to the generated theme"
grep -q -- '^run --command=/app/extra/rscode/bin/rscode com.rokartur.rscode --install-extension' "$RSCODE_CALLS" ||
  fail "RSCode's extensions install without opening its window" "$(cat "$RSCODE_CALLS")"
pass "VS Code theme sync handles RSCode"

# Sublime gets the generated theme copied into its Packages/User (native
# and Flatpak alike) and the colour scheme selected in its preferences.
printf 'THEME\n' >"$CURRENT_THEME/sublime.tmTheme"
SUBLIME_BIN="$TEST_HOME/sublime-bin"
mkdir -p "$SUBLIME_BIN"
cat >"$SUBLIME_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
[[ $1 == "subl" ]]
EOF3
cat >"$SUBLIME_BIN/reynard-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
chmod +x "$SUBLIME_BIN"/*
rm -r "$TEST_HOME/.local/share/flatpak/app"
PATH="$SUBLIME_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-sublime"
SUBLIME_PKG="$TEST_HOME/.config/sublime-text/Packages/User"
[[ $(<"$SUBLIME_PKG/Reynard.tmTheme") == "THEME" ]] ||
  fail "Sublime gets the generated theme in Packages/User"
grep -Fq '"color_scheme": "Packages/User/Reynard.tmTheme"' "$SUBLIME_PKG/Preferences.sublime-settings" ||
  fail "Sublime preferences select the Reynard colour scheme"
PATH="$SUBLIME_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-sublime"
[[ $(grep -c '"color_scheme"' "$SUBLIME_PKG/Preferences.sublime-settings") == 1 ]] ||
  fail "Syncing Sublime twice keeps one colour scheme choice"
pass "Sublime theme sync writes the theme and selects it"

cat >"$SUBLIME_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
exit 1
EOF3
mkdir -p "$TEST_HOME/.local/share/flatpak/app/com.sublimehq.SublimeText/current"
chmod +x "$SUBLIME_BIN"/*
PATH="$SUBLIME_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-sublime"
grep -Fq '"color_scheme": "Packages/User/Reynard.tmTheme"' \
  "$TEST_HOME/.var/app/com.sublimehq.SublimeText/config/sublime-text/Packages/User/Preferences.sublime-settings" ||
  fail "Flatpak Sublime gets the theme inside its sandbox"
pass "Sublime theme sync handles the Flatpak build"

# Zed gets the generated theme with the palette's appearance, selected in
# settings.json whatever form (string or object) the choice had there.
printf '{"name":"Reynard","themes":[{"name":"Reynard","appearance":"dark","style":{}}]}\n' \
  >"$CURRENT_THEME/zed.json"
printf 'mode = "light"\nbackground = "#ffffff"\n' >"$CURRENT_THEME/colors.toml"
ZED_BIN="$TEST_HOME/zed-bin"
ZED_CONFIG="$TEST_HOME/.var/app/dev.zed.Zed/config/zed"
mkdir -p "$ZED_BIN" "$ZED_CONFIG"
cat >"$ZED_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
exit 1
EOF3
mkdir -p "$TEST_HOME/.local/share/flatpak/app/dev.zed.Zed/current"
cat >"$ZED_BIN/reynard-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
chmod +x "$ZED_BIN"/*
cat >"$ZED_CONFIG/settings.json" <<'EOF3'
{
  // mine
  "theme": {"mode": "system", "light": "One Dark", "dark": "One Dark"},
  "font_size": 14
}
EOF3
PATH="$ZED_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-zed"
grep -Fq '"appearance": "light"' "$ZED_CONFIG/themes/reynard.json" ||
  fail "Zed theme takes the palette's light appearance"
grep -Fq '"theme": "Reynard"' "$ZED_CONFIG/settings.json" ||
  fail "Zed settings select the Reynard theme"
grep -Fxq '  // mine' "$ZED_CONFIG/settings.json" ||
  fail "Zed settings keep their comments"
PATH="$ZED_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-zed"
[[ $(grep -o '"theme"' "$ZED_CONFIG/settings.json" | wc -l) == 1 ]] ||
  fail "Syncing Zed twice keeps one theme choice"
pass "Zed theme sync writes its theme and selects it in settings"

# VS Code asks to restart extensions when an installed one changes its version, so
# a theme switch may only change the colors.
rm -f "$CURRENT_THEME/vscode.json"
printf '{"type":"dark","colors":{"a":"#111111"}}\n' >"$CURRENT_THEME/vscode-theme.json"
run_vscode_sync
registered=$(cat "$EXTENSIONS/extensions.json" "$EXTENSIONS/reynard-theme/package.json")
inode=$(stat -c %i "$EXTENSIONS/reynard-theme/themes/reynard-dark.json")
printf '{"type":"dark","colors":{"a":"#222222"}}\n' >"$CURRENT_THEME/vscode-theme.json"
run_vscode_sync
[[ $(cat "$EXTENSIONS/extensions.json" "$EXTENSIONS/reynard-theme/package.json") == "$registered" ]] ||
  fail "VS Code theme sync leaves the extension itself alone when the colors change"
cmp -s "$CURRENT_THEME/vscode-theme.json" "$EXTENSIONS/reynard-theme/themes/reynard-dark.json" &&
  [[ $(stat -c %i "$EXTENSIONS/reynard-theme/themes/reynard-dark.json") == "$inode" ]] ||
  fail "VS Code theme sync rewrites the colors in place"
pass "VS Code theme sync changes the colors without changing the extension"
