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
printf '{"type":"dark"}\n' >"$CURRENT_THEME/vscode-theme.json"

EDITOR_PROBE_LOG="$TEST_HOME/editor-probes.log" \
  CURSOR_SHIM_CALLED="$TEST_HOME/cursor-shim-called" \
  PATH="$FAKE_BIN:$ROOT/bin:$PATH" \
  HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode"

[[ ! -e $TEST_HOME/cursor-shim-called ]] || fail "VS Code theme sync ignores a PATH-provided Cursor Agent shim"
[[ ! -e $TEST_HOME/.config/Cursor/User/settings.json ]] || fail "VS Code theme sync skips Cursor when no Cursor executable is available"
pass "VS Code theme sync leaves an uninstalled Cursor alone"

# Asking the editor for anything boots Electron, on every theme switch.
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
EOF

chmod +x "$EDITOR_BIN"/*

run_vscode_sync() {
  rm -f "$EDITOR_LOG"
  EDITOR_LOG="$EDITOR_LOG" \
    PATH="$EDITOR_BIN:$ROOT/bin:$PATH" \
    HOME="$TEST_HOME" \
    "$ROOT/bin/reynard-theme-set-vscode"
}

run_vscode_sync
[[ ! -e $EDITOR_LOG ]] || fail "VS Code theme sync never starts the editor" "$(<"$EDITOR_LOG")"
grep -q '"workbench.colorTheme": "Reynard"' "$TEST_HOME/.config/Code/User/settings.json" || fail "VS Code theme sync selects Reynard's theme"
pass "VS Code theme sync selects Reynard's theme without starting the editor"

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
mkdir -p "$CURSOR_BIN"
cat >"$CURSOR_BIN/reynard-cmd-present" <<'EOF3'
#!/bin/bash
[[ $1 == "cursor" ]]
EOF3
cat >"$CURSOR_BIN/reynard-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
printf '#!/bin/bash\n' >"$CURSOR_BIN/flatpak"
rm -r "$TEST_HOME/.local/share/flatpak/app"
mkdir -p "$TEST_HOME/.local/share/flatpak/app/co.anysphere.cursor/current"
chmod +x "$CURSOR_BIN"/*
PATH="$CURSOR_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/reynard-theme-set-vscode"
grep -q '"workbench.colorTheme": "Reynard"' "$TEST_HOME/.var/app/co.anysphere.cursor/config/Cursor/User/settings.json" ||
  fail "Flatpak Cursor gets the theme inside its sandbox"
[[ ! -e $TEST_HOME/.config/Cursor ]] || fail "Flatpak Cursor comes before a cursor command"
pass "VS Code theme sync handles the Flatpak Cursor"

rm -r "$TEST_HOME/.local/share/flatpak/app"
mkdir -p "$TEST_HOME/.local/share/flatpak/app/com.rokartur.rscode/current"
PATH="$FLATPAK_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" "$ROOT/bin/reynard-theme-set-vscode"
grep -q '"workbench.colorTheme": "Reynard"' "$TEST_HOME/.rscode/User/settings.json" || fail "RSCode gets the theme"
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
