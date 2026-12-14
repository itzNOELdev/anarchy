#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
mkdir -p "$mock_bin" "$test_home"

cat >"$mock_bin/anarchy-pkg-add" <<'SH'
#!/bin/bash
printf 'pkg:%s\n' "$*" >>"$ANARCHY_TEST_LOG"
exit "${ANARCHY_TEST_PKG_STATUS:-0}"
SH

cat >"$mock_bin/anarchy-font-set" <<'SH'
#!/bin/bash
printf 'font:%s\n' "$*" >>"$ANARCHY_TEST_LOG"
SH

for command in anarchy-pkg-aur-add flatpak; do
  cat >"$mock_bin/$command" <<'SH'
#!/bin/bash
exit 0
SH
done

cat >"$mock_bin/setsid" <<'SH'
#!/bin/bash
printf 'launch:%s\n' "$*" >>"$ANARCHY_TEST_LOG"
SH

cat >"$mock_bin/anarchy-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\n' "$1" >"$ANARCHY_TEST_PRESENTATION"
SH

# The curated installer is anarchy-pkg-add here: what it installs is what is checked.
ln -s anarchy-pkg-add "$mock_bin/anarchy-pkg-add-curated"
chmod +x "$mock_bin"/*

export HOME="$test_home"
export ANARCHY_TEST_LOG="$test_tmp/launch.log"
export ANARCHY_TEST_PRESENTATION="$test_tmp/presentation"
export PATH="$mock_bin:$PATH"

wait_for_launch() {
  local expected="$1"

  for ((attempt = 0; attempt < 100; attempt++)); do
    grep -Fxq "$expected" "$ANARCHY_TEST_LOG" && return 0
    sleep 0.01
  done

  return 1
}

assert_detached_software_launch() {
  local id="$1"
  local desktop_id="$2"

  : >"$ANARCHY_TEST_LOG"
  ANARCHY_PATH="$ROOT" bash "$ROOT/bin/anarchy-software" install "$id"

  wait_for_launch "launch:uwsm-app -- gtk-launch $desktop_id" ||
    fail "$id launches its desktop entry through setsid and gtk-launch in a UWSM scope"
  pass "$id detaches its scoped desktop-entry launch"
}

assert_detached_software_launch epic com.heroicgameslauncher.hgl
assert_detached_software_launch heroic com.heroicgameslauncher.hgl
assert_detached_software_launch steam com.valvesoftware.Steam

