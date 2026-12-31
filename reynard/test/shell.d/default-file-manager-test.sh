#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
installed_dir="$test_tmp/installed"
mime_log="$test_tmp/mime-log"
terminal_log="$test_tmp/terminal-log"
launch_log="$test_tmp/launch-log"
mkdir -p "$mock_bin" "$test_home" "$installed_dir"
: >"$installed_dir/stash"

export HOME="$test_home"
export REYNARD_TEST_INSTALLED_DIR="$installed_dir"
export REYNARD_TEST_MIME_LOG="$mime_log"
export REYNARD_TEST_TERMINAL_LOG="$terminal_log"
export REYNARD_TEST_LAUNCH_LOG="$launch_log"
export PATH="$mock_bin:$ROOT/bin:$PATH"

cat >"$mock_bin/reynard-cmd-missing" <<'SH'
#!/bin/bash
[[ ! -e $REYNARD_TEST_INSTALLED_DIR/$1 ]]
SH

cat >"$mock_bin/reynard-software" <<'SH'
#!/bin/bash
if [[ $1 == "install" && $2 == "yazi" ]]; then
  : >"$REYNARD_TEST_INSTALLED_DIR/yazi"
  exit 0
fi
exit 1
SH

cat >"$mock_bin/reynard-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_TERMINAL_LOG"
SH

cat >"$mock_bin/reynard-launch-tui" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_LAUNCH_LOG"
SH

cat >"$mock_bin/uwsm-app" <<'SH'
#!/bin/bash
printf 'uwsm:%s\0' "$*" >>"$REYNARD_TEST_LAUNCH_LOG"
SH

cat >"$mock_bin/xdg-mime" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_TEST_MIME_LOG"
SH

chmod +x "$mock_bin"/*

state_file="$test_home/.local/state/reynard/defaults/file-manager"

[[ $(reynard-default-file-manager) == "stash" ]] ||
  fail "with nothing stored the default file manager is Stash"
pass "Stash is the default file manager when nothing is chosen"

reynard-default-file-manager stash
[[ $(<"$state_file") == "stash" ]] || fail "choosing Stash is stored"
grep -Fxq "default inode/directory reynard-files.desktop" "$mime_log" ||
  fail "choosing Stash points folders at the generic Files entry"
pass "choosing Stash stores it and points folders at the generic entry"

: >"$installed_dir/yazi"
reynard-default-file-manager yazi
[[ $(reynard-default-file-manager) == "yazi" ]] ||
  fail "an installed Yazi becomes the default file manager"
grep -Fxq "default inode/directory reynard-files.desktop" "$mime_log" ||
  fail "choosing Yazi points folders at the generic Files entry"
pass "choosing an installed Yazi stores it and points folders at the generic entry"

rm -f "$installed_dir/yazi"
[[ $(reynard-default-file-manager) == "stash" ]] ||
  fail "a removed Yazi reports Stash, the fallback that launches"
[[ $(<"$state_file") == "yazi" ]] ||
  fail "reporting the fallback leaves the stored choice alone"
pass "a removed default file manager reports the fallback it launches"

reynard-default-file-manager yazi
[[ $(tr '\0' ' ' <"$terminal_log") == "reynard-default-file-manager --install yazi " ]] ||
  fail "choosing a missing Yazi opens its installer instead of selecting it"
[[ $(<"$state_file") == "yazi" ]] || fail "the uninstalled choice is not stored"
pass "choosing a missing Yazi opens the installer first"

reynard-default-file-manager --install yazi
[[ $(reynard-default-file-manager) == "yazi" ]] ||
  fail "Yazi becomes the default once installed"
pass "the installer path ends with Yazi as the default"

: >"$launch_log"
reynard-launch-files /home/x/project
[[ $(tr '\0' ' ' <"$launch_log") == "--app-id=org.reynard.yazi yazi /home/x/project " ]] ||
  fail "launching files opens the chosen Yazi at the path"
rm -f "$installed_dir/yazi"
: >"$launch_log"
reynard-launch-files /home/x/project
grep -Fq "uwsm:-- stash /home/x/project" "$launch_log" ||
  fail "launching files falls back to Stash once Yazi is removed"
pass "launching files follows the effective default"

if reynard-default-file-manager bogus 2>/dev/null; then
  fail "an unknown file manager is rejected"
fi
pass "an unknown file manager is rejected"
