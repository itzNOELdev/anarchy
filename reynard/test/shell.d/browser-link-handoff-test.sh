#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
applications="$test_tmp/data/applications"
mkdir -p "$mock_bin" "$applications" "$test_tmp/config" "$test_tmp/system/applications" "$test_tmp/home"

export HOME="$test_tmp/home"
export XDG_CONFIG_HOME="$test_tmp/config"
export XDG_CONFIG_DIRS="$test_tmp/etc"
export XDG_DATA_HOME="$test_tmp/data"
export XDG_DATA_DIRS="$test_tmp/system"
export XDG_CURRENT_DESKTOP=Hyprland
export PATH="$mock_bin:$ROOT/bin:$PATH"
unset BROWSER

for command in chromium firefox reynard-notification-send update-desktop-database; do
  printf '#!/bin/bash\n' >"$mock_bin/$command"
done
chmod +x "$mock_bin"/*

for entry in "chromium:org.chromium.Chromium.desktop" "firefox:org.mozilla.firefox.desktop"; do
  browser=${entry%%:*}
  desktop=${entry#*:}
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s %%U\nMimeType=x-scheme-handler/http;x-scheme-handler/https;text/html;\n' \
    "$browser" "$browser" >"$test_tmp/system/applications/$desktop"
done

cp "$ROOT/applications/reynard-browser.desktop" "$applications/"
cp "$ROOT/config/hyprland-mimeapps.list" "$XDG_CONFIG_HOME/"

grep -qxF "Exec=reynard-launch-browser %U" "$applications/reynard-browser.desktop" ||
  fail "the link entry opens links through reynard-launch-browser"
pass "the link entry opens links through reynard-launch-browser"

reynard-default-browser firefox || fail "setting the default browser succeeds behind the link entry"
grep -qxF "x-scheme-handler/https=org.mozilla.firefox.desktop" "$XDG_CONFIG_HOME/mimeapps.list" ||
  fail "setting the default browser records it in mimeapps.list" "$(cat "$XDG_CONFIG_HOME/mimeapps.list")"
[[ $(reynard-cmd-default-browser) == "org.mozilla.firefox.desktop" ]] ||
  fail "the default browser is the one behind the link entry" "actual: $(reynard-cmd-default-browser)"
[[ $(reynard-default-browser) == "firefox" ]] || fail "the default browser reads back by name"
pass "setting the default browser keeps the link entry in front of it"

[[ $(xdg-mime query default x-scheme-handler/https) == "reynard-browser.desktop" ]] ||
  fail "xdg-open sends links to the link entry"
if command -v gio >/dev/null; then
  gio_default=$(gio mime x-scheme-handler/https)
  gio_default=${gio_default%%$'\n'*}
  [[ $gio_default == *"reynard-browser.desktop"* ]] ||
    fail "the desktop portal sends links to the link entry" "$gio_default"
fi
pass "xdg-open and the desktop portal send links to the link entry"

reynard-default-browser chromium || fail "changing the default browser succeeds behind the link entry"
[[ $(reynard-cmd-default-browser) == "org.chromium.Chromium.desktop" ]] || fail "a change of default browser takes effect"
pass "a change of default browser takes effect"

rm "$XDG_CONFIG_HOME/mimeapps.list"
[[ $(reynard-cmd-default-browser) != "reynard-browser.desktop" ]] ||
  fail "the link entry is never taken for the browser, which would launch itself"
pass "the link entry is never taken for the browser"
