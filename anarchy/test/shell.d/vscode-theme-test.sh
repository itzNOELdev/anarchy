#!/bin/bash

source "$(dirname "$0")/base-test.sh"

TEST_HOME=$(mktemp -d)
trap 'rm -rf "$TEST_HOME"' EXIT

FAKE_BIN="$TEST_HOME/bin"
CURRENT_THEME="$TEST_HOME/.local/state/anarchy/current/theme"
mkdir -p "$FAKE_BIN" "$CURRENT_THEME"

cat >"$FAKE_BIN/anarchy-cmd-present" <<'EOF'
#!/bin/bash
printf '%s\n' "$1" >>"$EDITOR_PROBE_LOG"
exit 1
EOF

cat >"$FAKE_BIN/anarchy-toggle-enabled" <<'EOF'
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
  "$ROOT/bin/anarchy-theme-set-vscode"

grep -Fxq "$TEST_HOME/.local/bin/cursor" "$TEST_HOME/editor-probes.log" ||
  fail "VS Code theme sync probes the installer Cursor location"
[[ ! -e $TEST_HOME/cursor-shim-called ]] || fail "VS Code theme sync ignores a PATH-provided Cursor Agent shim"
[[ ! -e $TEST_HOME/.config/Cursor/User/settings.json ]] || fail "VS Code theme sync skips Cursor when no Cursor executable is available"
pass "VS Code theme sync selects the installed Cursor executable"

# Whether the theme's extension is installed comes from the editor's extension
# registry, so a theme switch doesn't boot Electron for --list-extensions.
EDITOR_BIN="$TEST_HOME/editor-bin"
EXTENSIONS="$TEST_HOME/.vscode/extensions"
EDITOR_LOG="$TEST_HOME/editor.log"
mkdir -p "$EDITOR_BIN"

cat >"$EDITOR_BIN/anarchy-cmd-present" <<'EOF'
#!/bin/bash
[[ $1 == "code" ]]
EOF

cat >"$EDITOR_BIN/anarchy-toggle-enabled" <<'EOF'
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
printf '{"name":"Hackerman","extension":"Bjarne.hackerman-anarchy"}\n' >"$CURRENT_THEME/vscode.json"

run_vscode_sync() {
  rm -f "$EDITOR_LOG"
  EDITOR_LOG="$EDITOR_LOG" \
    LISTED_EXTENSIONS="${LISTED_EXTENSIONS:-}" \
    PATH="$EDITOR_BIN:$ROOT/bin:$PATH" \
    HOME="$TEST_HOME" \
    "$ROOT/bin/anarchy-theme-set-vscode"
}

editor_calls() {
  [[ -f $EDITOR_LOG ]] && cat "$EDITOR_LOG"
}

mkdir -p "$EXTENSIONS/bjarne.hackerman-anarchy-1.0.0"
printf '[{"identifier":{"id":"bjarne.hackerman-anarchy"},"version":"1.0.0","relativeLocation":"bjarne.hackerman-anarchy-1.0.0"}]\n' >"$EXTENSIONS/extensions.json"
run_vscode_sync
[[ -z $(editor_calls) ]] || fail "VS Code theme sync finds a registered extension without starting the editor" "$(editor_calls)"
grep -q '"workbench.colorTheme": "Hackerman"' "$TEST_HOME/.config/Code/User/settings.json" || fail "VS Code theme sync selects the theme of a registered extension"
pass "VS Code theme sync finds a registered extension without starting the editor"

printf '{"bjarne.hackerman-anarchy-1.0.0":true}\n' >"$EXTENSIONS/.obsolete"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-anarchy" ]] || fail "VS Code theme sync reinstalls an extension marked obsolete" "$(editor_calls)"
rm -f "$EXTENSIONS/.obsolete"
pass "VS Code theme sync reinstalls an extension marked obsolete"

rm -rf "$EXTENSIONS/bjarne.hackerman-anarchy-1.0.0"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-anarchy" ]] || fail "VS Code theme sync reinstalls a registered extension whose directory is gone" "$(editor_calls)"
pass "VS Code theme sync reinstalls a registered extension whose directory is gone"

printf '[]\n' >"$EXTENSIONS/extensions.json"
run_vscode_sync
[[ $(editor_calls) == "--install-extension Bjarne.hackerman-anarchy" ]] || fail "VS Code theme sync installs an unregistered extension" "$(editor_calls)"
pass "VS Code theme sync installs an unregistered extension"

rm -f "$EXTENSIONS/extensions.json"
LISTED_EXTENSIONS="bjarne.hackerman-anarchy" run_vscode_sync
[[ $(editor_calls) == "--list-extensions" ]] || fail "VS Code theme sync asks the editor when it has no extension registry" "$(editor_calls)"
pass "VS Code theme sync asks the editor when it has no extension registry"

# anarchy-theme-set reports a retint that exits non-zero, so skipping an
# editor by its toggle must still succeed.
SKIP_BIN="$TEST_HOME/skip-bin"
mkdir -p "$SKIP_BIN"
cat >"$SKIP_BIN/anarchy-toggle-enabled" <<'EOF2'
#!/bin/bash
[[ $1 == "skip-cursor-theme-changes" ]]
EOF2
chmod +x "$SKIP_BIN/anarchy-toggle-enabled"
EDITOR_PROBE_LOG="$TEST_HOME/editor-probes.log" PATH="$SKIP_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/anarchy-theme-set-vscode" || fail "VS Code theme sync succeeds when the last editor is skipped by its toggle"
pass "VS Code theme sync succeeds when the last editor is skipped by its toggle"

# With no native `code` command, the Flatpak build gets themed inside its
# sandbox and keeps the keyring backend in its own argv.json.
FLATPAK_BIN="$TEST_HOME/flatpak-bin"
mkdir -p "$FLATPAK_BIN"
cat >"$FLATPAK_BIN/anarchy-cmd-present" <<'EOF3'
#!/bin/bash
exit 1
EOF3
cat >"$FLATPAK_BIN/anarchy-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
cat >"$FLATPAK_BIN/flatpak" <<'EOF3'
#!/bin/bash
[[ $1 == info && $2 == --user && $3 == com.visualstudio.code ]]
EOF3
chmod +x "$FLATPAK_BIN"/*
PATH="$FLATPAK_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/anarchy-theme-set-vscode"
SANDBOX="$TEST_HOME/.var/app/com.visualstudio.code"
grep -q '"workbench.colorTheme"' "$SANDBOX/config/Code/User/settings.json" ||
  fail "Flatpak VS Code gets the theme inside its sandbox"
grep -q '"password-store"' "$SANDBOX/.vscode/argv.json" ||
  fail "Flatpak VS Code gets its keyring runtime argument inside its sandbox"
pass "VS Code theme sync handles the Flatpak build"

# Cursor where our installer puts it (~/.local/bin) gets themed and its
# theme extension installed, without any packaged /usr/bin/cursor.
CURSOR_BIN="$TEST_HOME/cursor-bin"
CURSOR_EXE="$TEST_HOME/.local/bin/cursor"
CURSOR_CALLS="$TEST_HOME/cursor-calls"
mkdir -p "$CURSOR_BIN" "$(dirname "$CURSOR_EXE")"
cat >"$CURSOR_BIN/anarchy-cmd-present" <<EOF3
#!/bin/bash
[[ \$1 == "$CURSOR_EXE" ]]
EOF3
cat >"$CURSOR_BIN/anarchy-toggle-enabled" <<'EOF3'
#!/bin/bash
exit 1
EOF3
cat >"$CURSOR_EXE" <<EOF3
#!/bin/bash
printf '%s\n' "\$*" >>"$CURSOR_CALLS"
EOF3
chmod +x "$CURSOR_BIN"/* "$CURSOR_EXE"
PATH="$CURSOR_BIN:$FAKE_BIN:$ROOT/bin:$PATH" HOME="$TEST_HOME" \
  "$ROOT/bin/anarchy-theme-set-vscode"
grep -q '"workbench.colorTheme": "Hackerman"' "$TEST_HOME/.config/Cursor/User/settings.json" ||
  fail "Cursor installed by the Anarchy installer gets the theme"
grep -Fxq -- "--install-extension Bjarne.hackerman-anarchy" "$CURSOR_CALLS" ||
  fail "Cursor installed by the Anarchy installer gets its theme extension" "$(cat "$CURSOR_CALLS" 2>/dev/null)"
pass "VS Code theme sync themes the installer Cursor"
