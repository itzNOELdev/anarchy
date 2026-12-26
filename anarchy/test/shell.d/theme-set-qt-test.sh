#!/bin/bash

# Qt Flatpaks take the theme from kdeglobals, so it is written with no Flatpak
# open too: one installed or opened later starts in the theme's colors.

source "$(dirname "$0")/base-test.sh"

TEST_HOME=$(mktemp -d)
trap 'rm -rf "$TEST_HOME"' EXIT

theme="$TEST_HOME/.local/state/anarchy/current/theme"
kdenlive="$TEST_HOME/.var/app/org.kde.kdenlive"
mkdir -p "$theme" "$TEST_HOME/bin" "$kdenlive/config"
printf '[Colors:Window]\nBackgroundNormal=1,2,3\n' >"$theme/qtengine.colors"

for command in flatpak busctl anarchy-notification-send; do
  printf '#!/bin/bash\necho "%s $*" >>"$HOME/calls"\n' "$command" >"$TEST_HOME/bin/$command"
  chmod +x "$TEST_HOME/bin/$command"
done
# No Flatpak is open for this user id.
set_qt() {
  env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME HOME="$TEST_HOME" XDG_RUNTIME_DIR="$TEST_HOME" \
    ANARCHY_PATH="$ROOT" PATH="$TEST_HOME/bin:$ROOT/bin:$PATH" \
    bash -c 'compgen() { return 1; }; export -f compgen; exec anarchy-theme-set-qt'
}

printf '[UiSettings]\nColorScheme=BreezeDark\n' >"$kdenlive/config/kdenlive-flatpakrc"
set_qt || fail "the Qt theme is set with no Flatpak open"
grep -qF "BackgroundNormal=1,2,3" "$TEST_HOME/.config/kdeglobals" || fail "the colors are written with no Flatpak open"
grep -qF -- "--env=QT_QPA_PLATFORMTHEME=kde" "$TEST_HOME/calls" || fail "Flatpaks are told to read the colors with none open"
if grep -q "^busctl" "$TEST_HOME/calls"; then
  fail "no app is signalled with none open"
fi
pass "a Flatpak opened later starts in the theme's colors"

grep -qx "ColorScheme=BreezeDark" "$kdenlive/config/kdenlive-flatpakrc" || fail "Kdenlive's settings are left alone during its first run"
printf '[version]\nversion=26\n\n[UiSettings]\nColorScheme=BreezeDark\n' >"$kdenlive/config/kdenlive-flatpakrc"
set_qt
grep -qx "ColorScheme=" "$kdenlive/config/kdenlive-flatpakrc" || fail "Kdenlive follows the desktop after its first run"
printf '[version]\nversion=26\n\n[UiSettings]\nColorScheme=BreezeLight\n' >"$kdenlive/config/kdenlive-flatpakrc"
set_qt
grep -qx "ColorScheme=BreezeLight" "$kdenlive/config/kdenlive-flatpakrc" || fail "a scheme chosen in Kdenlive is kept"
pass "Kdenlive follows the desktop unless another scheme was chosen in it"
