#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

mkdir -p "$tmp_dir/bin"

cat >"$tmp_dir/bin/mise" <<'SCRIPT'
#!/bin/bash
printf 'mise:%s\n' "$*" >>"$TEST_LOG"
SCRIPT
chmod +x "$tmp_dir/bin/mise"

cat >"$tmp_dir/bin/gum" <<'SCRIPT'
#!/bin/bash
printf 'gum:%s\n' "$*" >>"$TEST_GUM_LOG"
exit "${TEST_GUM_STATUS:-1}"
SCRIPT
chmod +x "$tmp_dir/bin/gum"

export TEST_GUM_LOG="$tmp_dir/gum-log"
touch "$TEST_GUM_LOG"

export TEST_LOG="$tmp_dir/log"
export PATH="$tmp_dir/bin:$PATH"
export ANARCHY_PATH="$ROOT"

fresh_home() {
  rm -rf "$tmp_dir/home"
  mkdir -p "$tmp_dir/home"
  export HOME="$tmp_dir/home"
}

# LM Studio's models follow a relocatable home, named only by the pointer file.
# They outlive the app, until the user has its data deleted.
fresh_home
mkdir -p "$tmp_dir/relocated-models/models" "$HOME/.config/LM Studio" "$HOME/.local/share/lm-studio"
printf '%s' "$tmp_dir/relocated-models" >"$HOME/.lmstudio-home-pointer"
touch "$HOME/.local/share/lm-studio/LM-Studio.AppImage"
"$ROOT/bin/anarchy-software" remove lm-studio >/dev/null
[[ ! -e $HOME/.local/share/lm-studio && -d $tmp_dir/relocated-models/models ]] ||
  fail "LM Studio removal takes the app and keeps its models"
pass "LM Studio removal takes the app and keeps its models"

"$ROOT/bin/anarchy-software" delete-data lm-studio >/dev/null
[[ ! -e $tmp_dir/relocated-models && ! -e "$HOME/.config/LM Studio" && ! -e $HOME/.lmstudio-home-pointer ]] ||
  fail "Deleting LM Studio's data follows a relocated home pointer"
pass "Deleting LM Studio's data follows a relocated home pointer"

# A pointer at the home folder, or at one it is in, would take everything.
for pointer in "$tmp_dir/home" "$tmp_dir" "$tmp_dir/home/Documents/../"; do
  fresh_home
  printf '%s' "$pointer" >"$HOME/.lmstudio-home-pointer"
  mkdir -p "$HOME/Documents"
  "$ROOT/bin/anarchy-software" delete-data lm-studio >/dev/null
  [[ -d $HOME/Documents ]] || fail "Deleting LM Studio's data refuses a pointer aimed at the home folder" "$pointer"
done
pass "Deleting LM Studio's data refuses a pointer aimed at the home folder"

# OpenClaw's gateway unit and web app launcher are the app's own; the agent
# state in ~/.openclaw is the user's.
cat >"$tmp_dir/bin/systemctl" <<'SCRIPT'
#!/bin/bash
printf 'systemctl:%s\n' "$*" >>"$TEST_LOG"
SCRIPT
chmod +x "$tmp_dir/bin/systemctl"

cat >"$tmp_dir/bin/openclaw" <<'SCRIPT'
#!/bin/bash
printf 'openclaw:%s\n' "$*" >>"$TEST_LOG"
exit 1
SCRIPT
chmod +x "$tmp_dir/bin/openclaw"

fresh_openclaw_home() {
  fresh_home
  mkdir -p "$HOME/.config/systemd/user/default.target.wants" \
    "$HOME/.local/share/applications" \
    "$HOME/.local/share/icons/hicolor/256x256/apps" \
    "$HOME/.local/state/anarchy/openclaw-stopped" \
    "$HOME/.openclaw"
  touch "$HOME/.config/systemd/user/openclaw-gateway.service" \
    "$HOME/.config/systemd/user/openclaw-gateway.service.bak" \
    "$HOME/.config/systemd/user/openclaw-gateway.service.reconcile-0f1e.bak" \
    "$HOME/.config/systemd/user/openclaw-gateway.service.reconcile-0f1e.receipt.bak" \
    "$HOME/.config/systemd/user/default.target.wants/openclaw-gateway.service" \
    "$HOME/.config/systemd/user/openclaw-node.service" \
    "$HOME/.config/systemd/user/default.target.wants/openclaw-node.service" \
    "$HOME/.local/share/applications/OpenClaw.desktop" \
    "$HOME/.local/share/icons/hicolor/256x256/apps/openclaw.png" \
    "$HOME/.local/state/anarchy/openclaw-stopped/gateway" \
    "$HOME/.openclaw/openclaw.json"
}

cat >"$tmp_dir/bin/gum" <<'SCRIPT'
#!/bin/bash
printf 'gum:%s\n' "$*" >>"$TEST_LOG"
exit 0
SCRIPT
chmod +x "$tmp_dir/bin/gum"

fresh_openclaw_home
"$ROOT/bin/anarchy-software" remove openclaw </dev/null >/dev/null

for gone in .config/systemd/user/openclaw-gateway.service \
  .config/systemd/user/openclaw-gateway.service.bak \
  .config/systemd/user/openclaw-gateway.service.reconcile-0f1e.bak \
  .config/systemd/user/openclaw-gateway.service.reconcile-0f1e.receipt.bak \
  .config/systemd/user/default.target.wants/openclaw-gateway.service \
  .config/systemd/user/openclaw-node.service \
  .config/systemd/user/default.target.wants/openclaw-node.service \
  .local/share/applications/OpenClaw.desktop \
  .local/share/icons/hicolor/256x256/apps/openclaw.png \
  .local/state/anarchy/openclaw-stopped; do
  [[ ! -e $HOME/$gone ]] || fail "OpenClaw removal removes app artifact $gone"
done
pass "OpenClaw removal removes units, launcher, icon, and stopped-unit records"

grep -q '^systemctl:--user disable --now openclaw-gateway.service$' "$TEST_LOG" ||
  fail "OpenClaw removal stops the gateway service"
grep -q '^systemctl:--user disable --now openclaw-node.service$' "$TEST_LOG" ||
  fail "OpenClaw removal stops the gateway service" "node host service left running"
for unit in openclaw-gateway.service openclaw-node.service; do
  grep -q "^systemctl:--user reset-failed $unit\$" "$TEST_LOG" ||
    fail "OpenClaw removal stops the gateway service" "$unit left in systemd's failed list"
done
pass "OpenClaw removal stops the gateway service"

[[ -f $HOME/.openclaw/openclaw.json ]] || fail "OpenClaw removal keeps the user's agent state"
! grep -q '^gum:' "$TEST_LOG" ||
  fail "OpenClaw removal keeps the user's agent state" "asked about ~/.openclaw without a terminal"
pass "OpenClaw removal keeps the user's agent state"

fresh_openclaw_home
mkdir -p "$HOME/.openclaw/bin" "$HOME/.openclaw/tools/node-v24.19.0/lib" "$HOME/.local/bin"
printf '#!/bin/bash\n' >"$HOME/.openclaw/bin/openclaw"
ln -s "$HOME/.openclaw/bin/openclaw" "$HOME/.local/bin/openclaw"
"$ROOT/bin/anarchy-software" remove openclaw </dev/null >/dev/null
[[ ! -e $HOME/.local/bin/openclaw && ! -L $HOME/.local/bin/openclaw ]] || fail "OpenClaw removal takes openclaw off PATH"
[[ -f $HOME/.openclaw/bin/openclaw && -d $HOME/.openclaw/tools && -f $HOME/.openclaw/openclaw.json ]] ||
  fail "OpenClaw removal keeps the OpenClaw that can open the state"

fresh_openclaw_home
mkdir -p "$HOME/.local/bin"
ln -s /opt/openclaw/openclaw "$HOME/.local/bin/openclaw"
"$ROOT/bin/anarchy-software" remove openclaw </dev/null >/dev/null
[[ -L $HOME/.local/bin/openclaw ]] || fail "OpenClaw removal takes openclaw off PATH" "someone else's link went with it"
pass "OpenClaw removal takes openclaw off PATH and keeps the copy that can open the state"

cat >"$tmp_dir/bin/openclaw" <<'SCRIPT'
#!/bin/bash
printf 'openclaw:%s\n' "$*" >>"$TEST_LOG"
rm -f "$HOME/.config/systemd/user/openclaw-$1.service" \
  "$HOME/.config/systemd/user/default.target.wants/openclaw-$1.service"
SCRIPT
chmod +x "$tmp_dir/bin/openclaw"

: >"$TEST_LOG"
fresh_openclaw_home
"$ROOT/bin/anarchy-software" remove openclaw </dev/null >/dev/null

grep -q '^openclaw:gateway uninstall$' "$TEST_LOG" ||
  fail "OpenClaw removal prefers upstream's own gateway teardown"
grep -q '^openclaw:node uninstall$' "$TEST_LOG" ||
  fail "OpenClaw removal prefers upstream's own gateway teardown" "node host not handed to upstream"
! grep -q '^systemctl:--user disable' "$TEST_LOG" ||
  fail "OpenClaw removal prefers upstream's own gateway teardown" "manual disable ran too"
pass "OpenClaw removal prefers upstream's own gateway teardown"

systemctl_calls_before=$(grep -c '^systemctl:' "$TEST_LOG" || true)
fresh_home
"$ROOT/bin/anarchy-software" remove openclaw >/dev/null
systemctl_calls_after=$(grep -c '^systemctl:' "$TEST_LOG" || true)

[[ $systemctl_calls_before == "$systemctl_calls_after" ]] ||
  fail "OpenClaw removal leaves systemd alone when onboarding never ran"
pass "OpenClaw removal leaves systemd alone when onboarding never ran"

cat >"$tmp_dir/bin/openclaw" <<'SCRIPT'
#!/bin/bash
printf 'openclaw:%s\n' "$*" >>"$TEST_LOG"
exit 1
SCRIPT
chmod +x "$tmp_dir/bin/openclaw"
cat >"$tmp_dir/bin/systemctl" <<'SCRIPT'
#!/bin/bash
printf 'systemctl:%s\n' "$*" >>"$TEST_LOG"
[[ $2 == disable ]] && exit 1
[[ $2 == is-active ]] && exit 0
exit 0
SCRIPT
chmod +x "$tmp_dir/bin/systemctl"

drop_calls_before=$(grep -c '^mise:uninstall' "$TEST_LOG" || true)
fresh_openclaw_home
rc=0
"$ROOT/bin/anarchy-software" remove openclaw >/dev/null 2>&1 || rc=$?
drop_calls_after=$(grep -c '^mise:uninstall' "$TEST_LOG" || true)

[[ $rc != 0 ]] || fail "OpenClaw removal aborts when the gateway cannot be stopped"
[[ -f $HOME/.config/systemd/user/openclaw-gateway.service ]] ||
  fail "OpenClaw removal aborts when the gateway cannot be stopped" "unit file deleted"
[[ $drop_calls_before == "$drop_calls_after" ]] ||
  fail "OpenClaw removal aborts when the gateway cannot be stopped" "runtime uninstalled anyway"
pass "OpenClaw removal aborts when the gateway cannot be stopped"

cat >"$tmp_dir/bin/systemctl" <<'SCRIPT'
#!/bin/bash
printf 'systemctl:%s\n' "$*" >>"$TEST_LOG"
echo "Failed to connect to user scope bus" >&2
exit 1
SCRIPT
chmod +x "$tmp_dir/bin/systemctl"

: >"$TEST_LOG"
fresh_openclaw_home
rc=0
"$ROOT/bin/anarchy-software" remove openclaw >/dev/null 2>&1 || rc=$?

[[ $rc != 0 ]] || fail "OpenClaw removal aborts when systemd cannot be reached"
[[ -f $HOME/.config/systemd/user/openclaw-gateway.service ]] ||
  fail "OpenClaw removal aborts when systemd cannot be reached" "unit file deleted"
! grep -q '^mise:uninstall' "$TEST_LOG" ||
  fail "OpenClaw removal aborts when systemd cannot be reached" "runtime uninstalled anyway"
pass "OpenClaw removal aborts when systemd cannot be reached"

fresh_openclaw_home
cat >"$tmp_dir/bin/systemctl" <<'SCRIPT'
#!/bin/bash
printf 'systemctl:%s\n' "$*" >>"$TEST_LOG"
SCRIPT
chmod +x "$tmp_dir/bin/systemctl"
mv "$tmp_dir/bin/mise" "$tmp_dir/mise.real"
printf '#!/bin/bash\nexit 1\n' >"$tmp_dir/bin/mise"
chmod +x "$tmp_dir/bin/mise"
if "$ROOT/bin/anarchy-software" remove openclaw >/dev/null 2>&1; then
  fail "OpenClaw removal fails when mise uninstall fails"
fi
[[ ! -e $HOME/.local/state/anarchy/openclaw-stopped/gateway ]] ||
  fail "OpenClaw removal drops a service's restart record with the service, before anything else can fail"
mv "$tmp_dir/mise.real" "$tmp_dir/bin/mise"
pass "OpenClaw removal drops a service's restart record with the service, before anything else can fail"
