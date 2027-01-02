#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

export REYNARD_PATH="$ROOT"

if "$ROOT/bin/reynard-cmd-present" -p; then
  fail "cmd-present treats an option-shaped command name literally"
fi
pass "cmd-present treats an option-shaped command name literally"

"$ROOT/bin/reynard-cmd-missing" -p ||
  fail "cmd-missing treats an option-shaped command name literally"
pass "cmd-missing treats an option-shaped command name literally"

"$ROOT/bin/reynard-cmd-present" bash || fail "cmd-present still finds an ordinary command"
pass "cmd-present still finds an ordinary command"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
mkdir -p "$mock_bin"

cat >"$mock_bin/grep" <<'STUB'
#!/bin/bash

if [[ $1 != "-qi" ]]; then
  exit 2
fi
shift

if [[ ${1:-} == "--help" ]]; then
  exit 0
elif [[ ${1:-} == "--" ]]; then
  shift
fi
[[ ${1:-} == "known-hardware" ]]
STUB
chmod +x "$mock_bin/grep"

if PATH="$mock_bin:$PATH" "$ROOT/bin/reynard-hw-match" --help; then
  fail "hw-match treats an option-shaped hardware pattern literally"
fi
pass "hw-match treats an option-shaped hardware pattern literally"

PATH="$mock_bin:$PATH" "$ROOT/bin/reynard-hw-match" known-hardware ||
  fail "hw-match still accepts an ordinary hardware pattern"
pass "hw-match still accepts an ordinary hardware pattern"

pkill_calls="$test_tmp/pkill-calls"
cat >"$mock_bin/pkill" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_PKILL_CALLS:?}"
printf '<%s>\n' "$@" >"$REYNARD_TEST_PKILL_CALLS"
STUB
cat >"$mock_bin/setsid" <<'STUB'
#!/bin/bash

if [[ -n ${REYNARD_TEST_SETSID_CALLS:-} ]]; then
  printf '<%s>\n' "$@" >"$REYNARD_TEST_SETSID_CALLS"
fi
exit 0
STUB
chmod +x "$mock_bin/pkill" "$mock_bin/setsid"

PATH="$mock_bin:$PATH" REYNARD_TEST_PKILL_CALLS="$pkill_calls" \
  "$ROOT/bin/reynard-restart-app" "-9 kitty"

pkill_argv=$(<"$pkill_calls")
[[ $pkill_argv == $'<-x>\n<-->\n<-9 kitty>' ]] ||
  fail "restart-app treats the application name as one literal pkill pattern" "$pkill_argv"
pass "restart-app treats the application name as one literal pkill pattern"

fake_home="$test_tmp/home"
editor_calls="$test_tmp/editor-calls"
mkdir -p "$fake_home/.local/state/reynard/defaults"
printf 'nvim\n' >"$fake_home/.local/state/reynard/defaults/editor"

cat >"$mock_bin/nvim" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_EDITOR_CALLS:?}"
printf '<%s>\n' "$@" >"$REYNARD_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/nvim"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" --inline -cquit

editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor separates an option-shaped path from editor options" "$editor_argv"
pass "launch-editor separates an option-shaped path from editor options"

cat >"$mock_bin/reynard-launch-tui" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_EDITOR_CALLS:?}"
printf '<%s>\n' "$@" >"$REYNARD_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/reynard-launch-tui"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" -cquit

editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<nvim>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor separates a terminal editor path from editor options" "$editor_argv"
pass "launch-editor separates a terminal editor path from editor options"

setsid_calls="$test_tmp/setsid-calls"
printf 'code\n' >"$fake_home/.local/state/reynard/defaults/editor"
cat >"$mock_bin/code" <<'STUB'
#!/bin/bash

exit 0
STUB
chmod +x "$mock_bin/code"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_SETSID_CALLS="$setsid_calls" \
  "$ROOT/bin/reynard-launch-editor" -cquit

setsid_argv=$(<"$setsid_calls")
[[ $setsid_argv == $'<uwsm-app>\n<-->\n<code>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor separates a graphical editor path from editor options" "$setsid_argv"
pass "launch-editor separates a graphical editor path from editor options"

# A removed Flatpak editor gives way to one that is installed, instead of failing
# in flatpak run.
rm -f "$mock_bin/code"
cat >"$mock_bin/flatpak" <<'STUB'
#!/bin/bash

exit 1
STUB
cat >"$mock_bin/reynard-software" <<'STUB'
#!/bin/bash

[[ $1 == "installed" && -n ${REYNARD_TEST_EDITOR:-} ]] && echo "$REYNARD_TEST_EDITOR"
STUB
cat >"$mock_bin/reynard-cmd-missing" <<'STUB'
#!/bin/bash

[[ ${1:-} == code || ( ${1:-} == nvim && -z ${REYNARD_TEST_EDITOR:-} ) ]]
STUB
printf '#!/bin/bash\n! reynard-cmd-missing "$@"\n' >"$mock_bin/reynard-cmd-present"
cp "$mock_bin/reynard-launch-tui" "$mock_bin/reynard-notification-send"
cat >"$mock_bin/vi" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_EDITOR_CALLS:?}"
printf '<vi>\n' >"$REYNARD_TEST_EDITOR_CALLS"
printf '<%s>\n' "$@" >>"$REYNARD_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin"/{flatpak,vi,reynard-software,reynard-cmd-missing,reynard-cmd-present}
run_editor() {
  : >"$editor_calls"
  HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
    "$ROOT/bin/reynard-launch-editor" "$@"
}

REYNARD_TEST_EDITOR=nvim run_editor --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor opens an installed editor when the default one was removed" "$editor_argv"
pass "launch-editor opens an installed editor when the default one was removed"

# The image has no editor of its own. Opening a file offers to install one, while
# git and sudoedit, which wait for the command, get vi.
run_editor -cquit && fail "launch-editor fails when there is no editor to open"
editor_argv=$(<"$editor_calls")
[[ $editor_argv == *$'\n<reynard-menu>\n<summon>\n<install.editor>\n'* ]] ||
  fail "launch-editor offers the editors to install when there is none" "$editor_argv"
run_editor --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<vi>\n<-->\n<-cquit>' ]] || fail "launch-editor --inline uses vi when there is no editor" "$editor_argv"
pass "launch-editor offers to install an editor when there is none, and uses vi where a command waits for it"
rm -f "$mock_bin"/{flatpak,vi,reynard-software,reynard-cmd-missing,reynard-cmd-present,reynard-notification-send}

# A window editor opens as an app, or falls back to vi without a display or with
# --terminal.
printf 'nvim\n' >"$fake_home/.local/state/reynard/defaults/editor"
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor runs a terminal editor inline" "$editor_argv"

printf 'zed\n' >"$fake_home/.local/state/reynard/defaults/editor"
printf '#!/bin/bash\n' >"$mock_bin/zeditor"
chmod +x "$mock_bin/zeditor"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_SETSID_CALLS="$setsid_calls" \
  "$ROOT/bin/reynard-launch-editor" -cquit
setsid_argv=$(<"$setsid_calls")
[[ $setsid_argv == $'<uwsm-app>\n<-->\n<zeditor>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor opens a window editor as an app" "$setsid_argv"

cat >"$mock_bin/vi" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_EDITOR_CALLS:?}"
printf '<vi>\n' >"$REYNARD_TEST_EDITOR_CALLS"
printf '<%s>\n' "$@" >>"$REYNARD_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/vi"

env -u WAYLAND_DISPLAY HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<vi>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor uses vi for a window editor without a display" "$editor_argv"

# --terminal keeps the edit in the calling terminal: a window editor gives way
# to vi, while a terminal editor is kept.
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" --terminal -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<vi>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor --terminal uses vi in place of a window editor" "$editor_argv"

printf 'nvim\n' >"$fake_home/.local/state/reynard/defaults/editor"
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 REYNARD_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/reynard-launch-editor" --terminal -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor --terminal keeps a terminal editor inline" "$editor_argv"
rm -f "$mock_bin/vi" "$fake_home/.local/state/reynard/defaults/editor"
pass "launch-editor opens a window editor as an app, and uses vi without a display or with --terminal"

hook_calls="$test_tmp/hook-calls"
hook_home="$test_tmp/hook-home"
printf '#!/bin/bash\n' >"$test_tmp/--help"
cat >"$mock_bin/basename" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_HOOK_CALLS:?}"
{
  printf 'basename'
  printf ' <%s>' "$@"
  printf '\n'
} >>"$REYNARD_TEST_HOOK_CALLS"
printf 'literal-hook\n'
STUB
cat >"$mock_bin/cp" <<'STUB'
#!/bin/bash

: "${REYNARD_TEST_HOOK_CALLS:?}"
{
  printf 'cp'
  printf ' <%s>' "$@"
  printf '\n'
} >>"$REYNARD_TEST_HOOK_CALLS"
STUB
for command in mkdir chmod; do
  printf '#!/bin/bash\nexit 0\n' >"$mock_bin/$command"
done
chmod +x "$mock_bin/basename" "$mock_bin/cp" "$mock_bin/mkdir" "$mock_bin/chmod"

: >"$hook_calls"
(
  cd -- "$test_tmp"
  HOME="$hook_home" PATH="$mock_bin:$PATH" REYNARD_TEST_HOOK_CALLS="$hook_calls" \
    "$ROOT/bin/reynard-hook-install" post-update --help >/dev/null
)

hook_argv=$(<"$hook_calls")
expected_hook_argv=$'basename <--> <--help>\ncp <--> <--help> <'"$hook_home"'/.config/reynard/hooks/post-update.d/literal-hook>'
[[ $hook_argv == $expected_hook_argv ]] ||
  fail "hook-install treats its source file as an operand" "$hook_argv"
pass "hook-install treats its source file as an operand"
