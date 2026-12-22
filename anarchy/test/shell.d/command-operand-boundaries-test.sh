#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

export ANARCHY_PATH="$ROOT"

if "$ROOT/bin/anarchy-cmd-present" -p; then
  fail "cmd-present treats an option-shaped command name literally"
fi
pass "cmd-present treats an option-shaped command name literally"

"$ROOT/bin/anarchy-cmd-missing" -p ||
  fail "cmd-missing treats an option-shaped command name literally"
pass "cmd-missing treats an option-shaped command name literally"

"$ROOT/bin/anarchy-cmd-present" bash || fail "cmd-present still finds an ordinary command"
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

if PATH="$mock_bin:$PATH" "$ROOT/bin/anarchy-hw-match" --help; then
  fail "hw-match treats an option-shaped hardware pattern literally"
fi
pass "hw-match treats an option-shaped hardware pattern literally"

PATH="$mock_bin:$PATH" "$ROOT/bin/anarchy-hw-match" known-hardware ||
  fail "hw-match still accepts an ordinary hardware pattern"
pass "hw-match still accepts an ordinary hardware pattern"

pkill_calls="$test_tmp/pkill-calls"
cat >"$mock_bin/pkill" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_PKILL_CALLS:?}"
printf '<%s>\n' "$@" >"$ANARCHY_TEST_PKILL_CALLS"
STUB
cat >"$mock_bin/setsid" <<'STUB'
#!/bin/bash

if [[ -n ${ANARCHY_TEST_SETSID_CALLS:-} ]]; then
  printf '<%s>\n' "$@" >"$ANARCHY_TEST_SETSID_CALLS"
fi
exit 0
STUB
chmod +x "$mock_bin/pkill" "$mock_bin/setsid"

PATH="$mock_bin:$PATH" ANARCHY_TEST_PKILL_CALLS="$pkill_calls" \
  "$ROOT/bin/anarchy-restart-app" "-9 kitty"

pkill_argv=$(<"$pkill_calls")
[[ $pkill_argv == $'<-x>\n<-->\n<-9 kitty>' ]] ||
  fail "restart-app treats the application name as one literal pkill pattern" "$pkill_argv"
pass "restart-app treats the application name as one literal pkill pattern"

fake_home="$test_tmp/home"
editor_calls="$test_tmp/editor-calls"
mkdir -p "$fake_home/.local/state/anarchy/defaults"
printf 'nvim\n' >"$fake_home/.local/state/anarchy/defaults/editor"

cat >"$mock_bin/nvim" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_EDITOR_CALLS:?}"
printf '<%s>\n' "$@" >"$ANARCHY_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/nvim"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --inline -cquit

editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor separates an option-shaped path from editor options" "$editor_argv"
pass "launch-editor separates an option-shaped path from editor options"

cat >"$mock_bin/anarchy-launch-tui" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_EDITOR_CALLS:?}"
printf '<%s>\n' "$@" >"$ANARCHY_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/anarchy-launch-tui"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" -cquit

editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<nvim>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor separates a terminal editor path from editor options" "$editor_argv"
pass "launch-editor separates a terminal editor path from editor options"

setsid_calls="$test_tmp/setsid-calls"
printf 'code\n' >"$fake_home/.local/state/anarchy/defaults/editor"
cat >"$mock_bin/code" <<'STUB'
#!/bin/bash

exit 0
STUB
chmod +x "$mock_bin/code"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_SETSID_CALLS="$setsid_calls" \
  "$ROOT/bin/anarchy-launch-editor" -cquit

setsid_argv=$(<"$setsid_calls")
[[ $setsid_argv == $'<uwsm-app>\n<-->\n<code>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor separates a graphical editor path from editor options" "$setsid_argv"
pass "launch-editor separates a graphical editor path from editor options"

# A removed flatpak editor (code with no flatpak app either) falls back to
# Neovim like a missing native editor, instead of failing in flatpak run.
rm -f "$mock_bin/code"
cat >"$mock_bin/anarchy-cmd-missing" <<'STUB'
#!/bin/bash

[[ ${1:-} == code ]]
STUB
cat >"$mock_bin/anarchy-cmd-present" <<'STUB'
#!/bin/bash

[[ ${1:-} == code ]] && exit 1
command -v "$1" >/dev/null 2>&1
STUB
cat >"$mock_bin/flatpak" <<'STUB'
#!/bin/bash

exit 1
STUB
chmod +x "$mock_bin/anarchy-cmd-missing" "$mock_bin/anarchy-cmd-present" "$mock_bin/flatpak"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --inline -cquit

editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor falls back to Neovim when the flatpak default editor was removed" "$editor_argv"
pass "launch-editor falls back to Neovim when the flatpak default editor was removed"
rm -f "$mock_bin/anarchy-cmd-missing" "$mock_bin/anarchy-cmd-present" "$mock_bin/flatpak"

# Neovim is the default without a saved choice, and a window editor opens as
# an app, or falls back to vi without a display or with --terminal.
rm -f "$fake_home/.local/state/anarchy/defaults/editor"
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor runs Neovim inline as the default editor" "$editor_argv"

printf 'zed\n' >"$fake_home/.local/state/anarchy/defaults/editor"
printf '#!/bin/bash\n' >"$mock_bin/zeditor"
chmod +x "$mock_bin/zeditor"

HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_SETSID_CALLS="$setsid_calls" \
  "$ROOT/bin/anarchy-launch-editor" -cquit
setsid_argv=$(<"$setsid_calls")
[[ $setsid_argv == $'<uwsm-app>\n<-->\n<zeditor>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor opens a window editor as an app" "$setsid_argv"

cat >"$mock_bin/vi" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_EDITOR_CALLS:?}"
printf '<vi>\n' >"$ANARCHY_TEST_EDITOR_CALLS"
printf '<%s>\n' "$@" >>"$ANARCHY_TEST_EDITOR_CALLS"
STUB
chmod +x "$mock_bin/vi"

env -u WAYLAND_DISPLAY HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --inline -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<vi>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor uses vi for a window editor without a display" "$editor_argv"

# --terminal keeps the edit in the calling terminal: a window editor gives way
# to vi, while a terminal editor is kept.
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --terminal -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<vi>\n<-->\n<-cquit>' ]] ||
  fail "launch-editor --terminal uses vi in place of a window editor" "$editor_argv"

printf 'nvim\n' >"$fake_home/.local/state/anarchy/defaults/editor"
HOME="$fake_home" PATH="$mock_bin:$ROOT/bin:$PATH" WAYLAND_DISPLAY=wayland-1 ANARCHY_TEST_EDITOR_CALLS="$editor_calls" \
  "$ROOT/bin/anarchy-launch-editor" --terminal -cquit
editor_argv=$(<"$editor_calls")
[[ $editor_argv == $'<-->\n<-cquit>' ]] ||
  fail "launch-editor --terminal keeps a terminal editor inline" "$editor_argv"
rm -f "$mock_bin/vi" "$fake_home/.local/state/anarchy/defaults/editor"
pass "launch-editor defaults to Neovim, opens a window editor as an app, and uses vi without a display or with --terminal"

hook_calls="$test_tmp/hook-calls"
hook_home="$test_tmp/hook-home"
printf '#!/bin/bash\n' >"$test_tmp/--help"
cat >"$mock_bin/basename" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_HOOK_CALLS:?}"
{
  printf 'basename'
  printf ' <%s>' "$@"
  printf '\n'
} >>"$ANARCHY_TEST_HOOK_CALLS"
printf 'literal-hook\n'
STUB
cat >"$mock_bin/cp" <<'STUB'
#!/bin/bash

: "${ANARCHY_TEST_HOOK_CALLS:?}"
{
  printf 'cp'
  printf ' <%s>' "$@"
  printf '\n'
} >>"$ANARCHY_TEST_HOOK_CALLS"
STUB
for command in mkdir chmod; do
  printf '#!/bin/bash\nexit 0\n' >"$mock_bin/$command"
done
chmod +x "$mock_bin/basename" "$mock_bin/cp" "$mock_bin/mkdir" "$mock_bin/chmod"

: >"$hook_calls"
(
  cd -- "$test_tmp"
  HOME="$hook_home" PATH="$mock_bin:$PATH" ANARCHY_TEST_HOOK_CALLS="$hook_calls" \
    "$ROOT/bin/anarchy-hook-install" post-update --help >/dev/null
)

hook_argv=$(<"$hook_calls")
expected_hook_argv=$'basename <--> <--help>\ncp <--> <--help> <'"$hook_home"'/.config/anarchy/hooks/post-update.d/literal-hook>'
[[ $hook_argv == $expected_hook_argv ]] ||
  fail "hook-install treats its source file as an operand" "$hook_argv"
pass "hook-install treats its source file as an operand"
