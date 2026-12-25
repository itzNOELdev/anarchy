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

for command in anarchy-pkg-aur-add; do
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
# No app is installed yet, so `flatpak info` finds none.
printf '#!/bin/bash\n[[ $1 != "info" ]]\n' >"$mock_bin/flatpak"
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

# Epic and Heroic are plain Flathub catalog entries now: they install through
# flatpak and leave the desktop alone instead of launching themselves.
for id in epic heroic; do
  : >"$ANARCHY_TEST_LOG"
  ANARCHY_PATH="$ROOT" bash "$ROOT/bin/anarchy-software" install "$id" >/dev/null 2>&1 ||
    fail "$id installs through its catalog route"
  [[ ! -s $ANARCHY_TEST_LOG ]] ||
    fail "$id installs without detaching a desktop-entry launch" "$(cat "$ANARCHY_TEST_LOG")"
done
pass "plain Flathub entries install without an automatic launch"

assert_detached_software_launch steam com.valvesoftware.Steam

