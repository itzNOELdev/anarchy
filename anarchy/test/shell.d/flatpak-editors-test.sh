#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

if [[ ! -x /usr/bin/host-spawn ]]; then
  skip "flatpak editors: this image has no host-spawn yet"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/bin" "$work/home/.local/share/mise/shims" "$work/home/.local/bin"
export HOME="$work/home" CALLS="$work/calls"
unset XDG_DATA_HOME

cat >"$work/bin/flatpak" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$CALLS"
case "$*" in
info\ com.visualstudio.code) [[ ! -e $HOME/removed ]] ;;
info\ *) exit 1 ;;
"override --user --show "*) cat "$HOME/override" 2>/dev/null || true ;;
esac
SH
printf '#!/bin/bash\n' >"$work/bin/systemctl"
printf '#!/bin/bash\n' >"$work/bin/anarchy-theme-set-vscode"
for command in "$work/home/.local/share/mise/shims/mytool" "$work/home/.local/bin/bash" "$work/bin/systool"; do
  printf '#!/bin/bash\n' >"$command"
done
chmod +x "$work/bin"/* "$work/home/.local/share/mise/shims/mytool" "$work/home/.local/bin/bash"

run() {
  PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$work/bin:/usr/bin" "$ROOT/bin/anarchy-provision-flatpak-editors" "$1"
}

forwarders="$HOME/.local/share/anarchy/flatpak-editors"
settings="$HOME/.var/app/com.visualstudio.code/config/Code/User/settings.json"
mkdir -p "${settings%/*}"
printf '{\n  // mine\n  "editor.fontSize": 14\n}\n' >"$settings"

run vscode
[[ -x $forwarders/user/mytool && -x $forwarders/system/systool && ! -e $forwarders/system/mytool ]] ||
  fail "the user's own commands come apart from the system's" "$(ls "$forwarders/user")"
[[ ! -e $forwarders/user/bash ]] || fail "the sandbox keeps the shell its launchers run on"
grep -Fq -- "--env=PATH=/app/bin:$forwarders/user:/usr/bin:$forwarders/system com.visualstudio.code" "$CALLS" ||
  fail "the user's commands come before the sandbox's, the system's after" "$(cat "$CALLS")"
pass "Flatpak editors get the system's commands"

run vscode
grep -Fxq '  // mine' "$settings" && [[ $(grep -c 'defaultProfile.linux' "$settings") == 1 ]] ||
  fail "the terminal is added once and settings keep their comments" "$(cat "$settings")"
printf '{\n  "terminal.integrated.defaultProfile.linux": "fish"\n}\n' >"$settings"
printf '[Environment]\nPATH=/mine\n' >"$HOME/override"
: >"$CALLS"
run vscode
[[ $(<"$settings") == $'{\n  "terminal.integrated.defaultProfile.linux": "fish"\n}' ]] ||
  fail "a terminal the user picked stays" "$(cat "$settings")"
! grep -q -- '--env=PATH' "$CALLS" || fail "a PATH override the user made stays"
pass "Flatpak editors keep the user's own terminal and PATH"

touch "$HOME/removed"
run --refresh
[[ ! -e $forwarders ]] || fail "the forwarders go once no editor needs them"
pass "Forwarders go with the last Flatpak editor"
