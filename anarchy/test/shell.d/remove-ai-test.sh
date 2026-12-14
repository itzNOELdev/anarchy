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
fresh_home
mkdir -p "$tmp_dir/relocated-models/models"
printf '%s' "$tmp_dir/relocated-models" >"$HOME/.lmstudio-home-pointer"
mkdir -p "$HOME/.config/LM Studio"
"$ROOT/bin/anarchy-software" remove lm-studio >/dev/null

[[ ! -e $tmp_dir/relocated-models ]] || fail "LM Studio removal follows a relocated home pointer"
pass "LM Studio removal follows a relocated home pointer"

[[ ! -e "$HOME/.config/LM Studio" ]] || fail "LM Studio removal deletes its config"
pass "LM Studio removal deletes its config"

# A pointer that resolves to the home directory itself would take everything.
fresh_home
printf '%s' "$HOME" >"$HOME/.lmstudio-home-pointer"
mkdir -p "$HOME/Documents"
"$ROOT/bin/anarchy-software" remove lm-studio >/dev/null

[[ -d $HOME/Documents ]] || fail "LM Studio removal refuses a pointer aimed at the home directory"
pass "LM Studio removal refuses a pointer aimed at the home directory"

# T3 Code bootstraps the agents it drives; their state outlives it.
fresh_home
mkdir -p "$HOME/.config/t3code" "$HOME/.t3" "$HOME/.grok" "$HOME/.local/share/opencode" "$HOME/.npm"
touch "$HOME/.claude.json"
"$ROOT/bin/anarchy-software" remove t3-code >/dev/null

[[ ! -e $HOME/.t3 ]] || fail "T3 Code removal deletes its own data"
pass "T3 Code removal deletes its own data"

for kept in .grok .claude.json .npm .local/share/opencode; do
  [[ -e $HOME/$kept ]] || fail "T3 Code removal keeps the agent state it bootstrapped" "$kept"
done
pass "T3 Code removal keeps the agent state it bootstrapped"

# The AppImage install leaves its app, launchers, icons, update cache and `t3` link.
fresh_home
mkdir -p "$HOME/.local/share/t3code" "$HOME/.local/share/applications" "$HOME/.local/share/icons/hicolor/512x512/apps" \
  "$HOME/.cache/t3code-updater" "$HOME/.config/t3code-v2" "$HOME/.t3/bin" "$HOME/.local/bin"
touch "$HOME/.local/share/t3code/T3-Code.AppImage" "$HOME/.local/share/applications/t3code.desktop" \
  "$HOME/.local/share/applications/com.t3tools.T3Code.desktop" "$HOME/.local/share/icons/com.t3tools.T3Code.desktop.png" \
  "$HOME/.local/share/icons/hicolor/512x512/apps/t3code.png" "$HOME/.local/share/applications/other.desktop"
ln -s "$HOME/.t3/bin/t3" "$HOME/.local/bin/t3"
"$ROOT/bin/anarchy-software" remove t3-code >/dev/null

for gone in .local/share/t3code .local/share/applications/t3code.desktop .local/share/applications/com.t3tools.T3Code.desktop \
  .local/share/icons/com.t3tools.T3Code.desktop.png .local/share/icons/hicolor/512x512/apps/t3code.png \
  .cache/t3code-updater .config/t3code-v2 .local/bin/t3; do
  [[ ! -e $HOME/$gone && ! -L $HOME/$gone ]] || fail "T3 Code removal deletes what its app install left" "$gone"
done
[[ -e $HOME/.local/share/applications/other.desktop ]] || fail "T3 Code removal keeps other launchers"
pass "T3 Code removal deletes the app, its launchers, icons, update cache and t3 link"

fresh_home
mkdir -p "$HOME/.local/bin"
echo "#!/bin/sh" >"$HOME/.local/bin/t3"
"$ROOT/bin/anarchy-software" remove t3-code >/dev/null
[[ -f $HOME/.local/bin/t3 ]] || fail "T3 Code removal keeps a t3 the user put there"
pass "T3 Code removal keeps a t3 the user put there"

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
