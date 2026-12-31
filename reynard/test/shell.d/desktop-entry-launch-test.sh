#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
mkdir -p "$mock_bin" "$test_home"

cat >"$mock_bin/reynard-pkg-add" <<'SH'
#!/bin/bash
printf 'pkg:%s\n' "$*" >>"$REYNARD_TEST_LOG"
exit "${REYNARD_TEST_PKG_STATUS:-0}"
SH

cat >"$mock_bin/reynard-font-set" <<'SH'
#!/bin/bash
printf 'font:%s\n' "$*" >>"$REYNARD_TEST_LOG"
SH

for command in reynard-pkg-aur-add; do
  cat >"$mock_bin/$command" <<'SH'
#!/bin/bash
exit 0
SH
done

cat >"$mock_bin/setsid" <<'SH'
#!/bin/bash
printf 'launch:%s\n' "$*" >>"$REYNARD_TEST_LOG"
SH

cat >"$mock_bin/reynard-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\n' "$1" >"$REYNARD_TEST_PRESENTATION"
SH

# The curated installer is reynard-pkg-add here: what it installs is what is checked.
ln -s reynard-pkg-add "$mock_bin/reynard-pkg-add-curated"
# No app is installed yet, so `flatpak info` finds none.
printf '#!/bin/bash\n[[ $1 != "info" ]]\n' >"$mock_bin/flatpak"
chmod +x "$mock_bin"/*

export HOME="$test_home"
export REYNARD_TEST_LOG="$test_tmp/launch.log"
export REYNARD_TEST_PRESENTATION="$test_tmp/presentation"
export PATH="$mock_bin:$PATH"

wait_for_launch() {
  local expected="$1"

  for ((attempt = 0; attempt < 100; attempt++)); do
    grep -Fxq "$expected" "$REYNARD_TEST_LOG" && return 0
    sleep 0.01
  done

  return 1
}

assert_detached_software_launch() {
  local id="$1"
  local desktop_id="$2"

  : >"$REYNARD_TEST_LOG"
  REYNARD_PATH="$ROOT" bash "$ROOT/bin/reynard-software" install "$id"

  wait_for_launch "launch:uwsm-app -- gtk-launch $desktop_id" ||
    fail "$id launches its desktop entry through setsid and gtk-launch in a UWSM scope"
  pass "$id detaches its scoped desktop-entry launch"
}

# Heroic is a plain Flathub catalog entry now: it installs through flatpak and
# leaves the desktop alone instead of launching itself.
for id in heroic; do
  : >"$REYNARD_TEST_LOG"
  REYNARD_PATH="$ROOT" bash "$ROOT/bin/reynard-software" install "$id" >/dev/null 2>&1 ||
    fail "$id installs through its catalog route"
  [[ ! -s $REYNARD_TEST_LOG ]] ||
    fail "$id installs without detaching a desktop-entry launch" "$(cat "$REYNARD_TEST_LOG")"
done
pass "plain Flathub entries install without an automatic launch"

assert_detached_software_launch steam com.valvesoftware.Steam

