#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

require_command jq
require_command python3

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
notifications="$test_tmp/notifications"
mkdir -p "$mock_bin" "$test_tmp/home/.claude" "$test_tmp/home/.codex"

cat >"$mock_bin/reynard-notification-send" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_TEST_NOTIFICATIONS"
SH

# Guard against any package install during sign-in, ahead of every PATH the
# tests use, so nothing real installs and we can assert the log stays empty.
pkg_bin="$test_tmp/pkg-bin"
export REYNARD_TEST_PKG_LOG="$test_tmp/pkg-log"
mkdir -p "$pkg_bin"
printf '#!/bin/bash\necho "pkexec $*" >>"$REYNARD_TEST_PKG_LOG"\n' >"$pkg_bin/pkexec"
printf '#!/bin/bash\nexit 0\n' >"$pkg_bin/reynard-region-global"
printf '#!/bin/bash\n[[ $1 != -Si || -z ${REYNARD_TEST_NOT_BUILT:-} ]]\n' >"$pkg_bin/pacman"
chmod +x "$pkg_bin"/*

# The CLIs report which home they were started in, and a login writes the
# identity a real one would into whichever home it was given.
cat >"$mock_bin/claude" <<'SH'
#!/bin/bash
if [[ ${1:-} == "auth" && ${2:-} == "login" ]]; then
  "${BROWSER:-reynard-test-default-browser}" "https://claude.com/oauth/authorize"
  if [[ -n ${REYNARD_TEST_LOGIN_HANGS:-} ]]; then
    echo $$ >"$REYNARD_TEST_LOGIN_HANGS"
    exec sleep 30
  fi
  [[ -n ${REYNARD_TEST_LOGIN_UUID:-} ]] || exit 1
  home=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  account_file="$home/.claude.json"
  [[ -z ${CLAUDE_CONFIG_DIR:-} ]] && account_file="$HOME/.claude.json"
  printf '{"oauthAccount":{"accountUuid":"%s","emailAddress":"%s","organizationName":"Work"}}\n' \
    "$REYNARD_TEST_LOGIN_UUID" "$REYNARD_TEST_LOGIN_EMAIL" >"$account_file"
  printf '{"claudeAiOauth":{"refreshToken":"%s","rateLimitTier":"default_claude_max_5x","subscriptionType":"max"}}\n' "$REYNARD_TEST_LOGIN_UUID-$$-$RANDOM" >"$home/.credentials.json"
  exit 0
fi
if [[ -n ${REYNARD_TEST_SHOW_PATH:-} ]]; then
  echo "$PATH"
  exit 0
fi
echo "claude home=${CLAUDE_CONFIG_DIR:-default} args=$*"
SH

cat >"$mock_bin/codex" <<'SH'
#!/bin/bash
# A session started as the primary, naming no home.
if [[ ${1:-} == "--hold" ]]; then
  sleep 30 &
  trap 'kill $! 2>/dev/null || true' TERM EXIT
  wait $!
  exit 0
fi
if [[ ${1:-} == "login" ]]; then
  "${BROWSER:-reynard-test-default-browser}" "https://auth.openai.com/oauth/authorize"
  claims=$(printf '{"email":"%s","https://api.openai.com/auth":{"chatgpt_plan_type":"pro"}}' "$REYNARD_TEST_LOGIN_EMAIL" | base64 -w0 | tr '+/' '-_' | tr -d '=')
  printf '{"auth_mode":"chatgpt","tokens":{"account_id":"%s","id_token":"h.%s.s"}}\n' "$REYNARD_TEST_LOGIN_UUID" "$claims" >"${CODEX_HOME:-$HOME/.codex}/auth.json"
  exit 0
fi
echo "codex home=${CODEX_HOME:-default} args=$*"
SH

# Grok keys its login by issuer and keeps the plan in the settings it caches,
# as a JSON string inside that file.
cat >"$mock_bin/grok" <<'SH'
#!/bin/bash
if [[ ${1:-} == "login" ]]; then
  "${BROWSER:-reynard-test-default-browser}" "https://auth.x.ai/oauth/authorize"
  home=${GROK_HOME:-$HOME/.grok}
  mkdir -p "$home"
  printf '{"https://auth.x.ai::client":{"key":"t","user_id":"%s","email":"%s"}}\n' \
    "${REYNARD_TEST_LOGIN_UUID:-u-grok}" "${REYNARD_TEST_LOGIN_EMAIL:-me@example.com}" >"$home/auth.json"
  printf '{"payload":"{\\"settings\\":{\\"subscription_tier_display\\":\\"SuperGrok\\"}}"}\n' >"$home/settings_cache.json"
  exit 0
fi
echo "grok home=${GROK_HOME:-default} args=$*"
SH

cat >"$mock_bin/reynard-test-default-browser" <<'SH'
#!/bin/bash
printf 'default %s\n' "$*" >>"$REYNARD_TEST_BROWSER_LOG"
SH

cat >"$mock_bin/reynard-agent-usage-update" <<'SH'
#!/bin/bash
SH

cat >"$mock_bin/reynard-install-chromium-claude" <<'SH'
#!/bin/bash
echo "$(basename "$0") $*" >>"$REYNARD_TEST_EXTENSION_LOG"
SH

cat >"$mock_bin/reynard-default-agent" <<'SH'
#!/bin/bash
echo "${REYNARD_TEST_DEFAULT_AGENT-claude}"
SH

# Removing a sign-in hides the agent through the running shell and signs out
# through the CLIs and the keyring, none of which a test may reach.
cat >"$mock_bin/reynard-shell" <<'SH'
#!/bin/bash
echo "$*" >>"$REYNARD_TEST_BAR_LOG"
SH
printf '#!/bin/bash\necho "$(basename "$0") $*" >>"$REYNARD_TEST_LOGOUTS"\n' >"$mock_bin/cursor-agent"
cp "$mock_bin/cursor-agent" "$mock_bin/muse"
# The keyring holds an entry while its file exists, and can be made to refuse
# or to be unreachable, which it says on stderr as the real one does.
# The keyring holds an entry per username while its file exists, and can be
# made unreachable or to keep what it's told to clear, saying so as the real
# one does. Like the real one, it's out of reach with the session bus disabled.
cat >"$mock_bin/secret-tool" <<'SH'
#!/bin/bash
if [[ -e $REYNARD_TEST_KEYRING.broken || ${DBUS_SESSION_BUS_ADDRESS:-} == "disabled:" ]]; then
  echo "secret-tool: Cannot autolaunch D-Bus without X11 \$DISPLAY" >&2
  exit 1
fi
cmd=$1
shift
user=""
while (( $# > 1 )); do
  [[ $1 == "username" ]] && user=$2
  shift
done
slot="$REYNARD_TEST_KEYRING.${user:-default}"
# "<pass> <fail>" in .flaky lets that many lookups through, then fails that
# many more, then the keyring recovers.
if [[ $cmd == "lookup" && -s $REYNARD_TEST_KEYRING.flaky ]]; then
  read -r pass left <"$REYNARD_TEST_KEYRING.flaky"
  if (( pass > 0 )); then
    echo "$((pass - 1)) $left" >"$REYNARD_TEST_KEYRING.flaky"
  elif (( left > 0 )); then
    echo "0 $((left - 1))" >"$REYNARD_TEST_KEYRING.flaky"
    echo "secret-tool: Timeout was reached" >&2
    exit 1
  fi
fi
case $cmd in
lookup) [[ -e $slot ]] && cat "$slot" ;;
store) cat >"$slot" ;;
clear) [[ -e $REYNARD_TEST_KEYRING.stuck ]] || rm -f "$slot" ;;
esac
SH

# agy signs in to the keyring when it can reach one, else to a file in its
# HOME, opening its page through xdg-open as the real one does, and writes
# what agy 1.6 does: the account's email beside its token, no id_token.
cat >"$mock_bin/xdg-open" <<'SH'
#!/bin/bash
printf 'unexpected xdg-open %s\n' "$*" >>"$REYNARD_TEST_BROWSER_LOG"
exit 1
SH

cat >"$mock_bin/agy" <<'SH'
#!/bin/bash
[[ $1 == "login" ]] || exit 0
# Real agy invokes xdg-open directly rather than $BROWSER.
[[ ${DBUS_SESSION_BUS_ADDRESS:-} == "disabled:" ]] && xdg-open "https://accounts.google.com/o/oauth2/auth"
[[ -n ${REYNARD_TEST_LOGIN_UUID:-} ]] || exit 1
payload=$(printf '{"auth_method":"consumer","id_token_email":"%s","token":{"access_token":"at-%s","refresh_token":"rt-%s"}}' "${REYNARD_TEST_LOGIN_EMAIL:-agy@example.com}" "$REYNARD_TEST_LOGIN_UUID" "$REYNARD_TEST_LOGIN_UUID")
# Like agy 1.6, it saves to a file of its own name, beside the older one.
if ! printf '%s' "$payload" | secret-tool store --label="Antigravity CLI OAuth" service gemini username antigravity 2>/dev/null; then
  mkdir -p "$HOME/.gemini/antigravity-cli"
  printf '%s' "$payload" >"$HOME/.gemini/antigravity-cli/antigravity-oauth-token-unified"
fi
SH

cat >"$mock_bin/reynard-launch-browser" <<'SH'
#!/bin/bash
printf '%s\n' "$*" >>"$REYNARD_TEST_BROWSER_LOG"
printf '%s\n' "$HOME" >>"$REYNARD_TEST_BROWSER_LOG.home"
SH

chmod +x "$mock_bin"/*

export HOME="$test_tmp/home"
export XDG_STATE_HOME="$test_tmp/state"
# No test reaches the running shell, whatever PATH it runs with.
export XDG_RUNTIME_DIR="$test_tmp/runtime"
mkdir -p "$XDG_RUNTIME_DIR"
export PATH="$pkg_bin:$mock_bin:$ROOT/bin:$PATH"
export REYNARD_PATH="$ROOT"
export REYNARD_TEST_NOTIFICATIONS="$notifications"
export REYNARD_TEST_BROWSER_LOG="$test_tmp/browser"
export REYNARD_TEST_EXTENSION_LOG="$test_tmp/extension"
export REYNARD_TEST_BAR_LOG="$test_tmp/bar" REYNARD_TEST_LOGOUTS="$test_tmp/logouts" REYNARD_TEST_KEYRING="$test_tmp/keyring"
# A session started by an account launch pins its home through these, and
# a run from inside one (an agent working on Reynard) must not inherit it.
unset CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOME BROWSER
unset REYNARD_AGENT_CLAUDE_HOME REYNARD_AGENT_CODEX_HOME REYNARD_AGENT_GROK_HOME

accounts="$XDG_STATE_HOME/reynard/agents/accounts"

echo '{"oauthAccount":{"accountUuid":"u-main","emailAddress":"me@example.com","organizationName":"Me"},"mcpServers":{"docs":{"command":"docs-mcp"}}}' >"$HOME/.claude.json"
echo '{"claudeAiOauth":{"rateLimitTier":"default_claude_max_20x","subscriptionType":"max"}}' >"$HOME/.claude/.credentials.json"
echo '{"theme":"custom:reynard"}' >"$HOME/.claude/settings.json"

# ---------------------------------------------------------------- single account

[[ -z $(reynard-agent-account-home claude) ]] || fail "a machine with one account routes nowhere"
[[ ! -e $accounts/claude.json ]] || fail "reading the active home never creates a registry"
pass "a machine with one account launches exactly as before"

list=$(reynard-agent-account-list claude --json)
[[ $(jq -c '.[0].accounts | map({id, label, plan, email, active, primary})' <<<"$list") == '[{"id":"main","label":"Main","plan":"Max 20x","email":"me@example.com","active":true,"primary":true}]' ]] ||
  fail "the existing login is listed as the primary account" "$list"
pass "the existing login is listed as the primary account"

# ------------------------------------------------------------------------- add

# A shared folder can be the person's own symlink that points nowhere yet, such
# as a dotfiles link whose target hasn't synced. Adding an account must leave it
# alone rather than fail on it.
ln -s "$test_tmp/dotfiles/claude-skills" "$HOME/.claude/skills"

REYNARD_TEST_LOGIN_UUID=u-work REYNARD_TEST_LOGIN_EMAIL=work@example.com \
  reynard-agent-account-add claude Work </dev/null >"$test_tmp/add-output" 2>&1 ||
  fail "adding an account works when a shared folder is a dangling symlink" "$(cat "$test_tmp/add-output")"
grep -q "Added Work (work@example.com)" "$test_tmp/add-output" || fail "adding an account reports who signed in" "$(cat "$test_tmp/add-output")"
grep -q "private window that opens" "$test_tmp/add-output" || fail "adding an account says to sign in within the private window"
[[ $(head -1 "$REYNARD_TEST_BROWSER_LOG") == "--private https://claude.com/oauth/authorize" ]] ||
  fail "a Claude login opens in a private window" "$(cat "$REYNARD_TEST_BROWSER_LOG")"
[[ $(cat "$REYNARD_TEST_EXTENSION_LOG") == "reynard-install-chromium-claude " ]] ||
  fail "signing in to Claude installs the Claude browser extension" "$(cat "$REYNARD_TEST_EXTENSION_LOG" 2>/dev/null)"
pass "adding an account signs in through the CLI's own login"
pass "signing in to Claude installs the Claude browser extension"

work="$accounts/claude/work"
parked="$accounts/claude/.primary"
# Adding an account switches to it, and every Claude session runs in
# ~/.claude, so its login moved there and Main's waits in a home of its own.
[[ $(jq -r .oauthAccount.accountUuid "$HOME/.claude.json") == u-work && $(jq -r .claudeAiOauth.rateLimitTier "$HOME/.claude/.credentials.json") == default_claude_max_5x ]] ||
  fail "an added account's login moves into ~/.claude" "$(cat "$HOME/.claude.json")"
[[ ! -e $work/.credentials.json ]] || fail "a moved login leaves no copy behind, since a refresh token works once"
[[ $(jq -r .claudeAiOauth.rateLimitTier "$parked/.credentials.json") == default_claude_max_20x && $(jq -r .oauthAccount.accountUuid "$parked/.claude.json") == u-main ]] ||
  fail "Main's login waits in its own home"
[[ $(jq -c .mcpServers "$HOME/.claude.json") == '{"docs":{"command":"docs-mcp"}}' && $(jq -c .mcpServers "$parked/.claude.json") == '{"docs":{"command":"docs-mcp"}}' ]] ||
  fail "moving logins keeps the rest of ~/.claude.json, and Main's home carries its settings"
[[ $(stat -c %a "$HOME/.claude/.credentials.json") == 600 && $(stat -c %a "$parked/.credentials.json") == 600 ]] || fail "moved logins stay private"
[[ $(readlink "$work/projects") == "$HOME/.claude/projects" ]] || fail "an added account shares conversation history with the primary"
[[ $(readlink "$work/settings.json") == "$HOME/.claude/settings.json" ]] || fail "an added account shares settings with the primary"
[[ $(readlink "$work/CLAUDE.md") == "$HOME/.claude/CLAUDE.md" && ! -e $HOME/.claude/CLAUDE.md ]] ||
  fail "a shared file the primary doesn't have yet is linked, so it's written there when it is"
[[ $(jq -c .mcpServers "$work/.claude.json") == '{"docs":{"command":"docs-mcp"}}' ]] || fail "an added account carries the primary's MCP servers"
[[ $(stat -c %a "$work") == 700 && $(stat -c %a "$accounts/claude.json") == 600 ]] || fail "account homes and the registry are private"
[[ $(readlink "$HOME/.claude/skills") == "$test_tmp/dotfiles/claude-skills" && $(readlink "$work/skills") == "$HOME/.claude/skills" ]] ||
  fail "a dangling shared symlink is left alone and still shared"
[[ -z $(find "$accounts/claude/.pending" -mindepth 1 -print -quit 2>/dev/null) ]] || fail "adding an account leaves no pending login behind"
pass "an added account shares everything but its login with the primary"

# A shared folder that isn't a folder at all (here a regular file) is still an
# error, and the half-made login home is cleaned up rather than left behind.
mv "$HOME/.claude/commands" "$test_tmp/commands-dir" 2>/dev/null || true
touch "$HOME/.claude/commands"
if REYNARD_TEST_LOGIN_UUID=u-broken REYNARD_TEST_LOGIN_EMAIL=broken@example.com \
  reynard-agent-account-add claude Broken </dev/null >"$test_tmp/broken-output" 2>&1; then
  fail "a shared folder that is a file stops the add"
fi
grep -Fq "Couldn't set up a home for the new account." "$test_tmp/broken-output" ||
  fail "the failed add reports the shared-folder setup error" "$(cat "$test_tmp/broken-output")"
[[ -z $(find "$accounts/claude/.pending" -mindepth 1 -print -quit 2>/dev/null) ]] ||
  fail "a failed account setup leaves no pending login behind" "$(ls -A "$accounts/claude/.pending")"
rm "$HOME/.claude/commands"
if [[ -d $test_tmp/commands-dir ]]; then
  mv "$test_tmp/commands-dir" "$HOME/.claude/commands"
fi
pass "a failed account setup is refused and cleans up after itself"

if REYNARD_TEST_LOGIN_UUID=u-work REYNARD_TEST_LOGIN_EMAIL=work@example.com \
  reynard-agent-account-add claude Again </dev/null >"$test_tmp/dup-output" 2>&1; then
  fail "adding the same account twice fails"
fi
grep -q "That's Work" "$test_tmp/dup-output" || fail "a duplicate login names the account it already is" "$(cat "$test_tmp/dup-output")"
[[ -z $(ls -A "$accounts/claude/.pending") ]] || fail "a duplicate login leaves no scratch home behind"
pass "adding an account that's already there is refused"

# ~/.claude was signed in to another account by hand since the registry was
# made; adding that login again is still the account seated there.
jq '.oauthAccount.accountUuid = "u-relogged"' "$HOME/.claude.json" >"$test_tmp/relogged.json"
cp "$HOME/.claude.json" "$test_tmp/original.json"
mv "$test_tmp/relogged.json" "$HOME/.claude.json"
if REYNARD_TEST_LOGIN_UUID=u-relogged REYNARD_TEST_LOGIN_EMAIL=me@example.com \
  reynard-agent-account-add claude Twin </dev/null >"$test_tmp/twin-output" 2>&1; then
  fail "a login matching ~/.claude's current sign-in is refused"
fi
grep -q "That's Work" "$test_tmp/twin-output" || fail "a login matching ~/.claude's current sign-in names the account seated there" "$(cat "$test_tmp/twin-output")"
mv "$test_tmp/original.json" "$HOME/.claude.json"
pass "duplicates are judged by who each home is signed in as now"

if REYNARD_TEST_LOGIN_UUID="" reynard-agent-account-add claude Nope </dev/null >/dev/null 2>&1; then
  fail "an abandoned login adds nothing"
fi
[[ $(reynard-agent-account-list claude --json | jq '.[0].accounts | length') == 2 ]] || fail "an abandoned login adds nothing"
pass "an abandoned login adds nothing"

REYNARD_TEST_LOGIN_UUID=u-next REYNARD_TEST_LOGIN_EMAIL=next@example.com \
  reynard-agent-account-add claude Next </dev/null >/dev/null
[[ $(reynard-agent-account-list claude --json | jq -r '.[0].accounts[] | select(.label == "Next") | .id') == "next-2" ]] ||
  fail "an account label can't take an id that routing already answers to"
pass "account ids stay clear of routing keywords"

# Its login is the one in ~/.claude now, so removing it hands sessions to the
# primary first rather than signing them out.
reynard-agent-account-remove claude next-2 </dev/null >/dev/null
[[ $(jq -r .oauthAccount.accountUuid "$HOME/.claude.json") == u-main && $(jq -r '.seated + " " + .active' "$accounts/claude.json") == "main main" && ! -e $accounts/claude/next-2 ]] ||
  fail "removing the seated account moves sessions to the primary, then forgets it" "$(cat "$accounts/claude.json")"
pass "removing the account sessions use hands them to another first"

: >"$REYNARD_TEST_EXTENSION_LOG"
REYNARD_TEST_LOGIN_UUID=acct-1 REYNARD_TEST_LOGIN_EMAIL=me@example.com \
  reynard-agent-account-add codex </dev/null >"$test_tmp/first-codex"
[[ ! -s $REYNARD_TEST_EXTENSION_LOG ]] ||
  fail "only Claude sign-ins install the Claude browser extension" "$(cat "$REYNARD_TEST_EXTENSION_LOG")"
[[ -f $HOME/.codex/auth.json && ! -d $accounts/codex ]] || fail "the first Codex account signs in to ~/.codex itself"
grep -qx "default https://auth.openai.com/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" ||
  fail "the first Codex account signs in through the normal browser" "$(cat "$REYNARD_TEST_BROWSER_LOG")"
[[ ! -e $HOME/.config/reynard/defaults/agent ]] || fail "a first sign-in leaves an existing default agent alone"
pass "the first account of a provider signs in to its own home in the normal browser"

REYNARD_TEST_LOGIN_UUID=acct-2 REYNARD_TEST_LOGIN_EMAIL=side@example.com \
  reynard-agent-account-add codex Side </dev/null >/dev/null
[[ $(reynard-agent-account-list codex --json | jq -c '.[0].accounts[1] | {id, email, plan}') == '{"id":"side","email":"side@example.com","plan":"Pro"}' ]] ||
  fail "a Codex account reads its identity from the login's token claims"
[[ $(readlink "$accounts/codex/side/sessions") == "$HOME/.codex/sessions" ]] || fail "a Codex account shares sessions with the primary"
grep -qx -- "--private https://auth.openai.com/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" ||
  fail "a Codex login opens in a private window" "$(cat "$REYNARD_TEST_BROWSER_LOG")"
[[ $(reynard-agent-account-exec codex) == "codex home=$accounts/codex/side args=" ]] ||
  fail "an added account becomes the one new sessions use" "$(reynard-agent-account-exec codex)"
reynard-agent-account-use codex main >/dev/null
pass "Codex accounts are added the same way"

REYNARD_TEST_DEFAULT_AGENT="" reynard-agent-account-add grok </dev/null >/dev/null
[[ $(cat "$HOME/.config/reynard/defaults/agent") == "grok" ]] ||
  fail "the first agent signed in on a machine with no default becomes the default"
[[ -s $HOME/.grok/auth.json ]] && grep -qx "default https://auth.x.ai/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" ||
  fail "a first Grok sign-in lands in ~/.grok through the normal browser"
pass "Grok signs in its first account"

REYNARD_TEST_LOGIN_UUID=u-grok-2 REYNARD_TEST_LOGIN_EMAIL=side@example.com \
  reynard-agent-account-add grok Side </dev/null >/dev/null
[[ $(reynard-agent-account-list grok --json | jq -c '.[0].accounts[1] | {id, email, plan}') == '{"id":"side","email":"side@example.com","plan":"SuperGrok"}' ]] ||
  fail "a Grok account reads its identity and plan from its own home" "$(reynard-agent-account-list grok --json)"
[[ $(readlink "$accounts/grok/side/sessions") == "$HOME/.grok/sessions" ]] ||
  fail "a Grok account shares sessions with the primary"
grep -qx -- "--private https://auth.x.ai/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" ||
  fail "a second Grok login opens in a private window" "$(cat "$REYNARD_TEST_BROWSER_LOG")"
reynard-agent-account-use grok side >/dev/null
[[ $(reynard-agent-account-exec grok --version) == "grok home=$accounts/grok/side args=--version" ]] || fail "grok starts as the active Grok account" "$(reynard-agent-account-exec grok --version)"
reynard-agent-account-use grok main >/dev/null
pass "Grok accounts are added and used like the others"

# ---------------------------------------------------------------------- routing

claude_account() { jq -r .oauthAccount.accountUuid "$HOME/.claude.json"; }

reynard-agent-account-use claude main >/dev/null
[[ $(claude_account) == u-main && $(jq -r .claudeAiOauth.rateLimitTier "$work/.credentials.json") == default_claude_max_5x && ! -e $parked/.credentials.json ]] ||
  fail "switching back puts Main's login in ~/.claude and Work's back in its own home"
use_output=$(reynard-agent-account-use claude work)
[[ -z $(reynard-agent-account-home claude) && $(claude_account) == u-work ]] || fail "Claude sessions start in ~/.claude, signed in as the account chosen"
[[ $use_output == "Claude sessions now use Work (Max 5x), running ones included." ]] || fail "use says running sessions follow" "$use_output"
grep -q "Claude sessions now use Work Running sessions use it too." "$notifications" || fail "switching says running sessions follow" "$(cat "$notifications")"
pass "use moves the chosen login into ~/.claude, so running sessions follow"

[[ $(reynard-agent-account-exec claude --version) == "claude home=default args=--version" ]] || fail "claude at a prompt starts in ~/.claude"
[[ $(CLAUDE_CONFIG_DIR=/elsewhere reynard-agent-account-exec claude) == "claude home=/elsewhere args=" ]] || fail "an explicit CLAUDE_CONFIG_DIR wins over the active account"
[[ $(reynard-agent-account-exec codex) == "codex home=default args=" ]] || fail "codex stays on its primary until switched"
# A dispatcher exists only while its CLI is installed: no claude command before
# Claude Code is.
dispatchers="$HOME/.local/state/reynard/agent-accounts/bin"
# Dispatch resolves its symlink target from /etc/reynard.conf when present;
# keep the test on the fixture tree instead of the test machine's.
export REYNARD_AGENT_CONF="$test_tmp/no-reynard.conf"
# Only the mocks, never a real agent CLI the machine running the test has: its
# own commands come from a copy of /usr/bin without them.
system_bin="$test_tmp/system-bin"
mkdir -p "$system_bin"
ln -s /usr/bin/* "$system_bin/"
rm -f "$system_bin/claude" "$system_bin/codex" "$system_bin/grok"
cli_only_path="$mock_bin:$ROOT/bin:$system_bin"
mv "$mock_bin/grok" "$test_tmp/grok-aside"
PATH=$cli_only_path reynard-agent-account-dispatch
[[ -x $dispatchers/claude && -x $dispatchers/codex && ! -e $dispatchers/grok ]] ||
  fail "only an installed CLI gets a dispatcher" "$(ls "$dispatchers")"
# One left by a CLI removed outside Reynard goes the first time it runs.
ln -s "$ROOT/bin/reynard-agent-account-exec" "$dispatchers/grok"
if PATH="$dispatchers:$cli_only_path" "$dispatchers/grok" 2>"$test_tmp/grok-missing"; then
  fail "a dispatcher without its CLI fails"
fi
[[ ! -e $dispatchers/grok && $(<"$test_tmp/grok-missing") == "grok: command not found" ]] ||
  fail "a dispatcher without its CLI removes itself and answers as a shell would" "$(<"$test_tmp/grok-missing")"
mv "$test_tmp/grok-aside" "$mock_bin/grok"
PATH=$cli_only_path reynard-agent-account-dispatch grok
[[ -x $dispatchers/grok ]] || fail "installing a CLI gives it a dispatcher"
pass "a dispatcher exists only while its CLI is installed"

# An install upgraded from Reynard 3 has ~/.local/share/reynard as a link into
# root's package tree, so dispatchers stay out of it.
mkdir -p "$test_tmp/package-tree" "$HOME/.local/share"
ln -sT "$test_tmp/package-tree" "$HOME/.local/share/reynard"
PATH=$cli_only_path reynard-agent-account-dispatch
[[ -z $(ls -A "$test_tmp/package-tree") ]] ||
  fail "dispatchers stay out of the linked package tree" "$(ls -A "$test_tmp/package-tree")"
rm "$HOME/.local/share/reynard"
pass "dispatchers stay out of the linked package tree"

# Started through its dispatcher, the CLI is the one past it on PATH, and the
# dispatchers stay first for whatever the agent runs, once.
[[ $(PATH="$dispatchers:$PATH" "$dispatchers/claude" --version) == "claude home=default args=--version" ]] ||
  fail "the claude dispatcher runs the real CLI as the active account"
agent_path=$(PATH="$dispatchers:$PATH:$dispatchers" REYNARD_TEST_SHOW_PATH=1 "$dispatchers/claude")
[[ $agent_path == "$dispatchers:"* && :${agent_path#"$dispatchers:"}: != *":$dispatchers:"* ]] ||
  fail "an agent's own subprocesses dispatch too" "$agent_path"
pass "account dispatch follows the active account"

# A dispatcher is a symlink to the packaged exec: it needs no PATH at all, so
# an interactive shell's stripped PATH (bin/ removed by common/rc) cannot
# break it the way the old bare-name scripts broke.
[[ -L $dispatchers/claude && $(readlink "$dispatchers/claude") == "$ROOT/bin/reynard-agent-account-exec" ]] ||
  fail "dispatchers symlink to the packaged exec" "$(ls -l "$dispatchers/claude")"
[[ $(env -i HOME="$HOME" PATH="$dispatchers:$mock_bin:/usr/bin:/bin" "$dispatchers/claude" --version) == "claude home=default args=--version" ]] ||
  fail "the claude dispatcher works with bin/ off PATH"
[[ $(env -i HOME="$HOME" PATH="$dispatchers:$mock_bin:/usr/bin:/bin" "$dispatchers/codex") == "codex home=default args=" ]] ||
  fail "the codex dispatcher derives its provider from its name"
pass "dispatchers work with the reynard bin directory off PATH"

# Another home's dispatchers on PATH, its name ending in a slash or not, are
# never taken for the CLI.
foreign="$test_tmp/other-home/.local/share/reynard/agent-accounts/bin"
mkdir -p "$foreign"
cp -P "$dispatchers"/{claude,grok} "$foreign/"
[[ $(PATH="$foreign/:$foreign:$cli_only_path" timeout 10 "$foreign/claude" --version) == "claude home=default args=--version" ]] ||
  fail "another home's dispatcher runs the real CLI"
mv "$mock_bin/grok" "$test_tmp/grok-aside"
if PATH="$foreign/:$foreign:$cli_only_path" REYNARD_PATH="$ROOT" "$ROOT/bin/reynard-software" detect grok; then
  fail "another home's dispatcher doesn't make its CLI installed"
fi
PATH="$foreign/:$foreign:$cli_only_path" reynard-agent-account-dispatch grok
[[ ! -e $dispatchers/grok ]] || fail "another home's dispatcher doesn't get a CLI a dispatcher"
mv "$test_tmp/grok-aside" "$mock_bin/grok"
PATH=$cli_only_path reynard-agent-account-dispatch grok
pass "another home's dispatchers are never taken for the CLI"

[[ $(REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent --inline) == "claude home=default args=--permission-mode auto" ]] ||
  fail "reynard-agent starts Claude in ~/.claude"
reynard-agent-account-use codex side >/dev/null
[[ $(REYNARD_TEST_DEFAULT_AGENT=codex reynard-agent --inline) == "codex home=$accounts/codex/side args=--approve-for-me" ]] ||
  fail "reynard-agent starts Codex as the active account"
pass "reynard-agent follows the active account"

reynard-agent-account-use claude next >/dev/null
[[ $(claude_account) == u-main ]] || fail "next cycles back to the primary"
pass "next cycles through accounts"

# With Claude as the default agent, the provider can be left out.
REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent-account-use work >/dev/null
[[ $(claude_account) == u-work ]] || fail "use without a provider picks the default agent's account"
REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent-account-use main >/dev/null
[[ $(claude_account) == u-main ]] || fail "use without a provider switches back to Main"
REYNARD_TEST_DEFAULT_AGENT=codex reynard-agent-account-use main >/dev/null
[[ -z $(reynard-agent-account-home codex) ]] || fail "the default agent decides which provider a short use means"
if REYNARD_TEST_DEFAULT_AGENT=pi reynard-agent-account-use work >/dev/null 2>&1; then
  fail "a default agent with no accounts still needs the provider named"
fi
pass "the provider defaults to your default agent"

# ----------------------------------------------------------------------- rename

reynard-agent-account-use claude work >/dev/null
rename_output=$(reynard-agent-account-rename claude work Day job)
# The suggested command names the provider, so it works whatever the default agent is.
[[ $rename_output == *"Switch to it with: reynard agent account use claude day-job" ]] ||
  fail "rename suggests a use command that names the provider" "$rename_output"
[[ $(reynard-agent-account-list claude --json | jq -c '.[0] | {active, renamed: (.accounts[] | select(.id == "day-job") | .label)}') == '{"active":"day-job","renamed":"Day job"}' ]] ||
  fail "renaming changes the label and the id it answers to, and the active account follows"
[[ $(jq -r .seated "$accounts/claude.json") == day-job && $(claude_account) == u-work && -d $work ]] ||
  fail "renaming leaves the account's login and home where they are"
REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent-account-rename day-job Work >/dev/null
[[ $(jq -r .seated "$accounts/claude.json") == work ]] || fail "a renamed account can be renamed back"
reynard-agent-account-rename claude main Personal >/dev/null
[[ $(reynard-agent-account-list claude --json | jq -r '.[0].accounts[] | select(.primary) | "\(.id) \(.home)"') == "personal $parked" ]] ||
  fail "the primary account can be renamed and keeps its login where it is"
reynard-agent-account-rename claude personal Main >/dev/null
# `primary` reaches the first login whatever it's called, as the manual says.
reynard-agent-account-rename claude primary Personal >/dev/null ||
  fail "primary names the primary account"
reynard-agent-account-rename claude primary Main >/dev/null
[[ $(reynard-agent-account-list claude --json | jq -r '.[0].accounts[] | select(.primary) | .id') == "main" ]] ||
  fail "primary still reaches the primary account after a rename"
if reynard-agent-account-rename claude work "" >/dev/null 2>&1; then
  fail "an account can't be renamed to nothing"
fi
pass "rename relabels an account without moving it"

# ------------------------------------------------------ running sessions follow

[[ $(jq -r '.accounts[] | select(.id == "work") | .login' "$accounts/claude.json") == "$HOME/.claude" && $(jq -r '.accounts[] | select(.primary) | .login' "$accounts/claude.json") == "$parked" ]] ||
  fail "the registry says where each login is, for the usage collector" "$(cat "$accounts/claude.json")"

# A session started in Work's own home before logins moved still holds its
# token there, so the login stays put until that session quits.
reynard-agent-account-use claude main >/dev/null
CLAUDE_CONFIG_DIR="$work" sleep 30 &
legacy=$!
use_output=$(reynard-agent-account-use claude work)
[[ $(reynard-agent-account-home claude) == "$work" && $(claude_account) == u-main && -f $work/.credentials.json ]] ||
  fail "a login a running session holds stays put, and new sessions start beside it"
[[ $use_output == *"Running sessions stay on Main."* && $use_output == *"(pid $legacy)"* ]] || fail "use names the sessions holding the login" "$use_output"
kill "$legacy"
wait "$legacy" 2>/dev/null || true
: >"$notifications"
reynard-agent-account-state alert claude >/dev/null
[[ -z $(reynard-agent-account-home claude) && $(claude_account) == u-work && ! -e $work/.credentials.json ]] ||
  fail "once those sessions quit, the next check moves the login into ~/.claude"
grep -q "Running sessions on Main moved over too." "$notifications" || fail "catching up says running sessions moved" "$(cat "$notifications")"
pass "a switch waits for sessions holding the login, then catches up"

# Claude's own refresh lock: one a crashed session left is taken over, and a
# live one is waited out, so a session never refreshes mid-move.
mkdir "$HOME/.claude/.oauth_refresh.lock"
touch -d '2 minutes ago' "$HOME/.claude/.oauth_refresh.lock"
reynard-agent-account-use claude main >/dev/null
[[ $(claude_account) == u-main && ! -e $HOME/.claude/.oauth_refresh.lock ]] || fail "a stale refresh lock is taken over and released"
mkdir "$HOME/.claude/.oauth_refresh.lock"
(
  sleep 0.5
  claude_account >"$test_tmp/during-refresh"
  rmdir "$HOME/.claude/.oauth_refresh.lock"
) &
reynard-agent-account-use claude work >/dev/null
wait
[[ $(cat "$test_tmp/during-refresh") == u-main && $(claude_account) == u-work ]] || fail "a move waits for a session renewing its sign-in"
pass "logins move under Claude's own locks"

# A move cut short can leave a copy behind, or the registry naming the wrong
# account; the next refresh puts both right from who ~/.claude is.
cp "$HOME/.claude/.credentials.json" "$work/.credentials.json"
jq '.seated = "main"' "$accounts/claude.json" >"$test_tmp/registry" && mv "$test_tmp/registry" "$accounts/claude.json"
reynard-agent-account-state refresh claude
[[ $(jq -r .seated "$accounts/claude.json") == work && ! -e $work/.credentials.json && -f $parked/.credentials.json ]] ||
  fail "refresh seats whoever ~/.claude is signed in as and drops the copy" "$(cat "$accounts/claude.json")"
pass "an interrupted move is put right"

# Killed between writing Work's token into ~/.claude and its profile, the
# move leaves Main's profile beside Work's token. Only the token says who it
# is, so Main's parked login is kept and ~/.claude takes Work's profile.
reynard-agent-account-use claude main >/dev/null
echo '{"claudeAiOauth":{"refreshToken":"main-token"}}' >"$HOME/.claude/.credentials.json"
echo '{"claudeAiOauth":{"refreshToken":"work-token"}}' >"$work/.credentials.json"
cp "$HOME/.claude/.credentials.json" "$parked/.credentials.json"
cp "$work/.credentials.json" "$HOME/.claude/.credentials.json"
reynard-agent-account-state refresh claude
[[ $(jq -r .claudeAiOauth.refreshToken "$parked/.credentials.json") == main-token && $(jq -r .seated "$accounts/claude.json") == work ]] ||
  fail "a half-made move never costs the parked login" "$(cat "$accounts/claude.json")"
[[ ! -e $work/.credentials.json && $(claude_account) == u-work ]] || fail "a half-made move is finished from the token's side"
pass "a move killed halfway keeps every login"

# Putting a half-made move right is saved before its copy goes, even when the
# command that noticed it then fails.
reynard-agent-account-use claude main >/dev/null
cp "$HOME/.claude/.credentials.json" "$parked/.credentials.json"
cp "$work/.credentials.json" "$HOME/.claude/.credentials.json"
if reynard-agent-account-use claude nobody >/dev/null 2>&1; then
  fail "using an unknown account fails"
fi
[[ $(jq -r .seated "$accounts/claude.json") == work && ! -e $work/.credentials.json ]] ||
  fail "a failed command still keeps what settle put right" "$(cat "$accounts/claude.json")"
reynard-agent-account-use claude main >/dev/null
pass "a correction survives the command that made it failing"

# ------------------------------------------------------- threshold and remove

REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent-account-threshold 90 >/dev/null
[[ $(jq -r .threshold "$accounts/claude.json") == 90 ]] || fail "threshold sets when an account is announced"
if reynard-agent-account-threshold claude soon >/dev/null 2>&1; then
  fail "threshold refuses anything but a percentage"
fi
pass "threshold sets when an account is announced"

reynard-agent-account-use claude main >/dev/null
# A session still running in the account keeps its login until it quits.
CLAUDE_CONFIG_DIR="$work" sleep 30 &
session=$!
if reynard-agent-account-remove claude work </dev/null >/dev/null 2>"$test_tmp/in-use"; then
  fail "an account a running session uses can't be removed"
fi
[[ -d $work ]] && grep -q "Quit it first" "$test_tmp/in-use" || fail "removing an account in use leaves it and says why" "$(cat "$test_tmp/in-use")"
kill "$session"; wait "$session" 2>/dev/null || true
reynard-agent-account-remove claude work </dev/null >/dev/null
[[ ! -e $work && -d $HOME/.claude/projects && -f $HOME/.claude/settings.json ]] || fail "removing an account deletes its home and nothing it links to"
[[ -z $(reynard-agent-account-home claude) && $(claude_account) == u-main ]] || fail "removing an account leaves ~/.claude as it was"
pass "remove forgets an added account without touching shared files"

# A registry that can't be saved leaves the new login pending for recovery,
# rather than in a home nothing can manage.
STATE="$ROOT/bin/reynard-agent-account-state" python3 - <<'PY' || fail "a failed registration rolls the new home back to pending"
import importlib.machinery, importlib.util, json, os, sys
loader = importlib.machinery.SourceFileLoader("state", os.environ["STATE"])
spec = importlib.util.spec_from_loader(loader.name, loader)
state = importlib.util.module_from_spec(spec)
loader.exec_module(state)

pending = state.begin("claude")
(pending / ".claude.json").write_text(json.dumps({"oauthAccount": {"accountUuid": "u-stranded", "emailAddress": "stranded@example.com"}}))
(pending / ".credentials.json").write_text(json.dumps({"claudeAiOauth": {"accessToken": "test-token"}}))

def broken_save(provider, registry):
  raise OSError("disk full")
state.save = broken_save

try:
  state.register("claude", "Stranded", pending)
except OSError:
  pass
else:
  sys.exit("register should fail when the registry can't be saved")
assert pending.is_dir(), "the login goes back to pending"
assert not (state.accounts_root() / "claude" / "stranded").exists(), "no home is left outside the registry"
# Remove the recoverable fixture before later tests.
import shutil
shutil.rmtree(pending)
PY
pass "a failed registration rolls the new home back to pending"

# A settings cache whose settings aren't an object costs only the plan.
STATE="$ROOT/bin/reynard-agent-account-state" python3 - <<'PY' || fail "a Grok settings cache of the wrong shape reads as no plan"
import importlib.machinery, importlib.util, json, os, tempfile
from pathlib import Path
loader = importlib.machinery.SourceFileLoader("state", os.environ["STATE"])
spec = importlib.util.spec_from_loader(loader.name, loader)
state = importlib.util.module_from_spec(spec)
loader.exec_module(state)

home = Path(tempfile.mkdtemp(dir=os.environ["HOME"]))
(home / "auth.json").write_text(json.dumps({"https://auth.x.ai::client": {"user_id": "u-odd", "email": "odd@example.com"}}))
(home / "settings_cache.json").write_text(json.dumps({"payload": json.dumps({"settings": "x"})}))
found = state.grok_identity(home)
assert found["plan"] == "" and found["email"] == "odd@example.com", found
PY
pass "a Grok settings cache of the wrong shape reads as no plan"

# ------------------------------------------------------------ panel add flow

check=$(reynard-agent-account-add --check)
[[ $check == $'claude additional\ncodex additional\ngrok additional\n'* && $'\n'$check$'\n' == *$'\nfireworks first\n'* ]] ||
  fail "--check says what adding would mean for each provider" "$check"
pass "--check says what adding would mean for each provider"

# Pay-as-you-go providers sign in with a pasted API key: checked first, then
# imported into OpenCode, without ever being a command argument.
fireworks_bin="$test_tmp/fireworks-bin"
mkdir -p "$fireworks_bin"
cat >"$fireworks_bin/reynard-agent-usage-fireworks" <<SH
#!/bin/bash
echo "\$*" >>"$test_tmp/fireworks-check-args"
SH
cat >>"$fireworks_bin/reynard-agent-usage-fireworks" <<'SH'
# A key saved elsewhere, as Z.ai's config file can hold one, would vouch for
# any key it was checked beside.
if [[ -f ${XDG_CONFIG_HOME:-$HOME/.config}/reynard/agents/fireworks.json ]]; then
  echo '{"usageStatusText":""}'
  exit
fi
case $FIREWORKS_API_KEY in
fw_good) echo '{"usageStatusText":""}' ;;
fw_offline) echo '{"usageStatusText":"Fireworks unavailable"}' ;;
*) echo '{"usageStatusText":"Sign-in expired"}' ;;
esac
SH
cat >"$fireworks_bin/mise" <<'SH'
#!/bin/bash
[[ $* == "where opencode" ]]
SH
cat >"$fireworks_bin/opencode" <<SH
#!/bin/bash
echo "\$* \$([[ \$2 == "import" ]] && jq -r '.[0].value.key')" >>"$test_tmp/fireworks-opencode"
SH
chmod +x "$fireworks_bin"/*

if PATH="$fireworks_bin:$PATH" reynard-agent-account-add --events fireworks <<<"fw_bad" >"$test_tmp/fireworks-refused" 2>&1 ||
  [[ -e $test_tmp/fireworks-opencode ]] ||
  ! grep -qx "@@reynard error Fireworks didn't accept that key." "$test_tmp/fireworks-refused"; then
  fail "a key Fireworks refuses is not saved, and says so" "$(cat "$test_tmp/fireworks-refused")"
fi
pass "a key Fireworks refuses is not saved, and says so"

# The check sees only the pasted key, not one saved elsewhere.
mkdir -p "$HOME/.config/reynard/agents"
echo '{"apiKey":"fw_saved"}' >"$HOME/.config/reynard/agents/fireworks.json"
if PATH="$fireworks_bin:$PATH" reynard-agent-account-add --events fireworks <<<"fw_bad" >/dev/null 2>&1 || [[ -e $test_tmp/fireworks-opencode ]]; then
  fail "a saved key can't vouch for a pasted one"
fi
rm "$HOME/.config/reynard/agents/fireworks.json"
pass "a saved key can't vouch for a pasted one"

# A key Fireworks couldn't be asked about isn't saved either, and says to retry.
if PATH="$fireworks_bin:$PATH" reynard-agent-account-add --events fireworks <<<"fw_offline" >"$test_tmp/fireworks-unchecked" 2>&1 ||
  [[ -e $test_tmp/fireworks-opencode ]] ||
  ! grep -qx "@@reynard error Couldn't reach Fireworks to check that key. Try again in a moment." "$test_tmp/fireworks-unchecked"; then
  fail "a key that couldn't be checked is not saved" "$(cat "$test_tmp/fireworks-unchecked")"
fi
pass "a key that couldn't be checked is not saved"

: >"$notifications"
: >"$test_tmp/fireworks-check-args"
PATH="$fireworks_bin:$PATH" reynard-agent-account-add --events fireworks <<<"fw_good" >"$test_tmp/fireworks-output"
[[ ! -e $HOME/.pi/agent/auth.json ]] || fail "a Fireworks key is not saved for pi"
grep -q "^auth import fw_good$" "$test_tmp/fireworks-opencode" && grep -q "^auth switch fireworks-ai reynard-" "$test_tmp/fireworks-opencode" ||
  fail "a Fireworks key is made opencode's active one" "$(cat "$test_tmp/fireworks-opencode")"
grep -q "^@@reynard key " "$test_tmp/fireworks-output" && grep -qx "@@reynard done Signed in to Fireworks." "$test_tmp/fireworks-output" ||
  fail "the panel is asked for the key and told the result" "$(cat "$test_tmp/fireworks-output")"
key_line=$(grep -n "^@@reynard key " "$test_tmp/fireworks-output" | cut -d: -f1 | head -1)
status_line=$(grep -n "^@@reynard status " "$test_tmp/fireworks-output" | cut -d: -f1 | tail -1)
(( key_line < status_line )) ||
  fail "key mode arrives before the sign-in status so the panel never flashes the browser prompt" "$(cat "$test_tmp/fireworks-output")"
[[ $(head -1 "$test_tmp/fireworks-check-args") == "--check-key" ]] ||
  fail "a Fireworks key is only checked, not read for its usage" "$(cat "$test_tmp/fireworks-check-args")"
grep -q "Fireworks is ready" "$notifications" && ! grep -q "OpenCode is ready" "$notifications" ||
  fail "a key's sign-in says the provider is ready, not OpenCode" "$(cat "$notifications")"
pass "a Fireworks key is saved in OpenCode"

# Removing a key's sign-in logs out each of the provider's OpenCode
# credentials, and only those.
remove_bin="$test_tmp/remove-bin"
mkdir -p "$remove_bin"
cat >"$remove_bin/opencode" <<SH
#!/bin/bash
case "\$1 \$2" in
"auth export") echo '[{"id":"reynard-1","integrationID":"fireworks-ai","value":{"type":"key","key":"fw_secret"}},{"id":"or-1","integrationID":"openrouter","value":{"type":"key","key":"or_secret"}},{"id":"mm-cn","integrationID":"minimax-cn","value":{"type":"key","key":"mm_secret"}}]' ;;
"auth logout") echo "\$*" >>"$test_tmp/opencode-logout" ;;
esac
SH
chmod +x "$remove_bin"/*
PATH="$remove_bin:$PATH" reynard-agent-account-remove fireworks </dev/null >"$test_tmp/fireworks-removed" 2>&1 ||
  fail "removing Fireworks works" "$(cat "$test_tmp/fireworks-removed")"
[[ $(cat "$test_tmp/opencode-logout") == "auth logout fireworks-ai reynard-1" ]] && ! grep -q secret "$test_tmp/fireworks-removed" ||
  fail "removing Fireworks logs out its OpenCode key alone, printing no key" "$(cat "$test_tmp/opencode-logout" "$test_tmp/fireworks-removed")"
# MiniMax's usage is read from its regional and coding-plan ids too.
: >"$test_tmp/opencode-logout"
PATH="$remove_bin:$PATH" reynard-agent-account-remove minimax </dev/null >/dev/null
[[ $(cat "$test_tmp/opencode-logout") == "auth logout minimax-cn mm-cn" ]] ||
  fail "removing MiniMax logs out a key under any id its usage is read from" "$(cat "$test_tmp/opencode-logout")"

grep -qx 'reynard.agents showAgent fireworks false' "$REYNARD_TEST_BAR_LOG" ||
  fail "removing Fireworks hides it, so a key read elsewhere doesn't bring it back" "$(cat "$REYNARD_TEST_BAR_LOG")"

# Gemini has no logout, so its sign-in is cleared where agy keeps it, and a
# keyring that won't let it go fails the removal, hiding nothing.
mkdir -p "$HOME/.gemini/antigravity-cli"
echo '{}' >"$HOME/.gemini/antigravity-cli/antigravity-oauth-token"
echo '{}' >"$REYNARD_TEST_KEYRING.antigravity"
touch "$REYNARD_TEST_KEYRING.stuck"
: >"$REYNARD_TEST_BAR_LOG"
if reynard-agent-account-remove gemini </dev/null >/dev/null 2>&1 || grep -q " false$" "$REYNARD_TEST_BAR_LOG"; then
  fail "a keyring that keeps Gemini's sign-in fails the removal and hides nothing"
fi
rm "$REYNARD_TEST_KEYRING.stuck"
# A keyring that can't be asked isn't one without the sign-in.
touch "$REYNARD_TEST_KEYRING.broken"
if reynard-agent-account-remove gemini </dev/null >/dev/null 2>&1 || grep -q " false$" "$REYNARD_TEST_BAR_LOG" ||
  [[ ! -e $HOME/.gemini/antigravity-cli/antigravity-oauth-token ]]; then
  fail "a keyring that can't be asked fails the Gemini removal and touches nothing"
fi
rm "$REYNARD_TEST_KEYRING.broken"
reynard-agent-account-remove gemini </dev/null >/dev/null
[[ ! -e $HOME/.gemini/antigravity-cli/antigravity-oauth-token && ! -e $REYNARD_TEST_KEYRING.antigravity ]] ||
  fail "removing Gemini clears agy's keyring entry and token file"
pass "removing a sign-in without accounts forgets it where its CLI keeps it"

: >"$notifications"
REYNARD_TEST_LOGIN_UUID=u-events REYNARD_TEST_LOGIN_EMAIL=events@example.com \
  reynard-agent-account-add --events claude Events </dev/null >"$test_tmp/events-output"
grep -qx "@@reynard status Sign in as the account you're adding in the private window that opens." "$test_tmp/events-output" ||
  fail "--events reports progress as tagged lines" "$(cat "$test_tmp/events-output")"
grep -qx "@@reynard done Added Events (events@example.com)." "$test_tmp/events-output" ||
  fail "--events reports the result as a tagged line" "$(cat "$test_tmp/events-output")"
grep -q "Claude Code is ready for more Tokens now flowing from Events account" "$notifications" ||
  fail "--events also notifies, in case the panel closed" "$(cat "$notifications")"
if REYNARD_TEST_LOGIN_UUID=u-events REYNARD_TEST_LOGIN_EMAIL=events@example.com \
  reynard-agent-account-add --events claude Again </dev/null >"$test_tmp/events-dup" 2>&1; then
  fail "--events fails a duplicate"
fi
grep -q "^@@reynard error That's Events" "$test_tmp/events-dup" || fail "--events reports a failure as a tagged line" "$(cat "$test_tmp/events-dup")"
pass "--events reports progress and results for the panel"

# An account that's added but can't be made active says so, rather than
# claiming tokens now flow from it.
: >"$notifications"
cat >"$mock_bin/reynard-agent-account-state" <<SH
#!/bin/bash
[[ \$1 == use ]] && exit 1
exec "$ROOT/bin/reynard-agent-account-state" "\$@"
SH
chmod +x "$mock_bin/reynard-agent-account-state"
REYNARD_TEST_LOGIN_UUID=u-stuck REYNARD_TEST_LOGIN_EMAIL=stuck@example.com \
  reynard-agent-account-add --events claude Stuck </dev/null >"$test_tmp/stuck-output"
rm "$mock_bin/reynard-agent-account-state"
grep -qx "@@reynard done Added Stuck (stuck@example.com), but couldn't switch new sessions to it." "$test_tmp/stuck-output" ||
  fail "an added account that can't be selected says so" "$(cat "$test_tmp/stuck-output")"
! grep -q "ready for more" "$notifications" || fail "an added account that can't be selected isn't announced as ready" "$(cat "$notifications")"
pass "an added account that can't be selected says so"

# A CLI that isn't installed isn't on PATH, though a dispatcher an earlier test
# wrote may be. The package installs before the login, through polkit since the
# panel has no terminal, rather than silently inside it. Only the mocks the add
# needs are on this PATH, not the mock Codex itself.
lazy_data="$test_tmp/lazy-mise"
lazy_bin="$test_tmp/lazy-bin"
lazy_pkexec="$test_tmp/lazy-pkexec"
lazy_path="$lazy_pkexec:$pkg_bin:$HOME/.local/state/reynard/agent-accounts/bin:$lazy_bin:$ROOT/bin:$system_bin"
mkdir -p "$lazy_bin" "$lazy_pkexec"
for helper in reynard-notification-send reynard-agent-usage-update reynard-default-agent reynard-launch-browser; do
  ln -s "$mock_bin/$helper" "$lazy_bin/$helper"
done
ln -s /usr/bin/true "$lazy_bin/herdr"
cat >"$lazy_bin/codex-bin" <<SH
#!/bin/bash
echo "run codex \$1" >>"$test_tmp/lazy-log"
exec "$mock_bin/codex" "\$@"
SH
cat >"$lazy_bin/mise" <<SH
#!/bin/bash
if [[ -n \${REYNARD_TEST_INSTALL_HANGS:-} ]]; then
  echo \$\$ >"\$REYNARD_TEST_INSTALL_HANGS"
  exec sleep 30
fi
[[ -z \${REYNARD_TEST_INSTALL_FAILS:-} ]] || exit 1
echo "mise \$*" >>"$test_tmp/lazy-log"
ln -sf "$lazy_bin/codex-bin" "$lazy_bin/codex"
SH
chmod +x "$lazy_bin/codex-bin" "$lazy_bin/mise"

add_lazy() {
  REYNARD_PATH="$ROOT" PATH="$lazy_path" MISE_DATA_DIR="$lazy_data" reynard-agent-account-add --events codex "$@" </dev/null
}

: >"$test_tmp/lazy-log"
if REYNARD_TEST_INSTALL_FAILS=1 add_lazy Lazy >"$test_tmp/lazy-failed" 2>&1; then
  fail "a CLI install that fails stops the add"
fi
grep -qx "@@reynard error Installing the Codex CLI didn't finish." "$test_tmp/lazy-failed" ||
  fail "a failed CLI install is reported as a tagged error" "$(cat "$test_tmp/lazy-failed")"
grep -q "^run codex" "$test_tmp/lazy-log" && fail "a failed CLI install never starts the login" "$(cat "$test_tmp/lazy-log")"

REYNARD_TEST_INSTALL_HANGS="$test_tmp/install.pid" REYNARD_PATH="$ROOT" PATH="$lazy_path" MISE_DATA_DIR="$lazy_data" \
  reynard-agent-account-add --events codex Slow </dev/null >/dev/null 2>&1 &
adding=$!
for _ in {1..30}; do
  [[ -s $test_tmp/install.pid ]] && break
  sleep 0.1
done
kill -TERM "$adding"
for _ in {1..20}; do
  kill -0 "$adding" 2>/dev/null || break
  sleep 0.1
done
cancelled=true
kill -0 "$adding" 2>/dev/null && cancelled=false
kill "$adding" 2>/dev/null || true
wait "$adding" 2>/dev/null || true
installing=$(cat "$test_tmp/install.pid")
for _ in {1..20}; do
  kill -0 "$installing" 2>/dev/null || break
  sleep 0.1
done
kill "$installing" 2>/dev/null && fail "cancelling stops the CLI install too"
[[ $cancelled == "true" ]] || fail "cancelling ends the add during a CLI install"
grep -q "^run codex" "$test_tmp/lazy-log" && fail "a cancelled install never starts the login" "$(cat "$test_tmp/lazy-log")"

: >"$test_tmp/lazy-log"
REYNARD_TEST_LOGIN_UUID=u-lazy REYNARD_TEST_LOGIN_EMAIL=lazy@example.com add_lazy Lazy >"$test_tmp/lazy-output" 2>&1 ||
  fail "adding an account installs its CLI first" "$(cat "$test_tmp/lazy-output")"
[[ $(grep '^@@reynard \(status\|install\)' "$test_tmp/lazy-output" | head -2) == "@@reynard install $(reynard-i18n agents.installingCli Codex)"$'\n'"@@reynard status $(reynard-i18n agents.signInPrivate)" ]] ||
  fail "a CLI install is reported before the sign-in" "$(cat "$test_tmp/lazy-output")"
[[ $(cat "$test_tmp/lazy-log") == $'mise use --global codex@latest\nrun codex login' ]] ||
  fail "the CLI is installed before its login runs" "$(cat "$test_tmp/lazy-log")"
grep -qx "@@reynard done Added Lazy (lazy@example.com)." "$test_tmp/lazy-output" ||
  fail "a sign-in after an install finishes as usual" "$(cat "$test_tmp/lazy-output")"

# Installed, by Reynard or some other way: it signs in directly.
: >"$test_tmp/lazy-log"
REYNARD_TEST_LOGIN_UUID=u-lazy-2 REYNARD_TEST_LOGIN_EMAIL=lazy2@example.com add_lazy Lazier >"$test_tmp/lazy-again" 2>&1 ||
  fail "an installed CLI signs in directly" "$(cat "$test_tmp/lazy-again")"
rm "$lazy_bin/codex"
# One the user's own mise config asks for counts too.
mkdir -p "$lazy_data/shims"
ln -s "$lazy_bin/codex-bin" "$lazy_data/shims/codex"
REYNARD_TEST_LOGIN_UUID=u-lazy-3 REYNARD_TEST_LOGIN_EMAIL=lazy3@example.com \
  REYNARD_PATH="$ROOT" PATH="$lazy_path:$lazy_data/shims" MISE_DATA_DIR="$lazy_data" reynard-agent-account-add --events codex Mised </dev/null >>"$test_tmp/lazy-again" 2>&1 ||
  fail "a CLI from the user's own mise signs in directly" "$(cat "$test_tmp/lazy-again")"
rm "$lazy_data/shims/codex"
grep -q "^@@reynard install" "$test_tmp/lazy-again" && fail "an installed CLI isn't installed again" "$(cat "$test_tmp/lazy-again")"
grep -q "^mise use" "$test_tmp/lazy-log" && fail "an installed CLI isn't installed again" "$(cat "$test_tmp/lazy-log")"
pass "a missing CLI is installed, with a way to cancel, before its sign-in"

# ------------------------------------------------------------------- reauth

: >"$REYNARD_TEST_BROWSER_LOG"
before=$(reynard-agent-account-list claude --json | jq '.[0].accounts | length')
reynard-agent-account-use claude main >/dev/null
rm -f "$accounts/claude/events/.credentials.json"
REYNARD_TEST_LOGIN_UUID=u-events REYNARD_TEST_LOGIN_EMAIL=events@example.com \
  reynard-agent-account-add --events --reauth events claude </dev/null >"$test_tmp/reauth-output"
grep -qx "@@reynard done Signed in to Claude again." "$test_tmp/reauth-output" || fail "--reauth reports the sign-in" "$(cat "$test_tmp/reauth-output")"
grep "ready again" "$notifications" | grep -qv -- "--exec" || fail "--reauth of an account sessions don't use offers no click to start the agent" "$(cat "$notifications")"
[[ -s $accounts/claude/events/.credentials.json ]] || fail "--reauth signs in to the account's own home"
[[ $(reynard-agent-account-list claude --json | jq '.[0].accounts | length') == "$before" ]] || fail "--reauth adds no account"
grep -qx -- "--private https://claude.com/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" || fail "--reauth of an added account uses a private window"

# The account sessions use signs in again in ~/.claude, where its login is,
# and still in a private window: the normal browser is the primary's.
reynard-agent-account-use claude events >/dev/null
: >"$REYNARD_TEST_BROWSER_LOG"
rm -f "$HOME/.claude/.credentials.json"
REYNARD_TEST_LOGIN_UUID=u-events REYNARD_TEST_LOGIN_EMAIL=events@example.com \
  reynard-agent-account-add --reauth events claude </dev/null >/dev/null
[[ -s $HOME/.claude/.credentials.json && $(claude_account) == u-events && $(jq -c .mcpServers "$HOME/.claude.json") != null && ! -e $HOME/.claude/.claude.json && ! -e $accounts/claude/events/.credentials.json ]] ||
  fail "--reauth of the seated account signs in to ~/.claude itself"
grep -qx -- "--private https://claude.com/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" || fail "--reauth of a seated added account still uses a private window"
[[ -z $(ls -A "$accounts/claude/.pending") ]] || fail "--reauth leaves no scratch home behind"

# Whoever signs in in the private window would become every running session's
# account, so it has to be the account being signed in again.
if REYNARD_TEST_LOGIN_UUID=u-stranger REYNARD_TEST_LOGIN_EMAIL=stranger@example.com \
  reynard-agent-account-add --reauth events claude </dev/null >"$test_tmp/wrong-reauth" 2>&1; then
  fail "--reauth as another account is refused"
fi
grep -q "That's stranger@example.com, not Events" "$test_tmp/wrong-reauth" && [[ $(claude_account) == u-events ]] ||
  fail "--reauth as another account says so and leaves ~/.claude alone" "$(cat "$test_tmp/wrong-reauth")"

# --reauth without an account is a mistake, not a request to add one.
: >"$REYNARD_TEST_BROWSER_LOG"
before=$(reynard-agent-account-list claude --json | jq '.[0].accounts | length')
for args in "--reauth" "--reauth --events"; do
  # shellcheck disable=SC2086
  if REYNARD_TEST_LOGIN_UUID=u-stray REYNARD_TEST_LOGIN_EMAIL=stray@example.com \
    reynard-agent-account-add $args </dev/null >/dev/null 2>&1; then
    fail "--reauth needs an account: $args"
  fi
done
[[ $(reynard-agent-account-list claude --json | jq '.[0].accounts | length') == "$before" && ! -s $REYNARD_TEST_BROWSER_LOG ]] ||
  fail "--reauth without an account adds nothing and opens no sign-in"
pass "--reauth without an account is refused"

: >"$REYNARD_TEST_BROWSER_LOG"
REYNARD_TEST_LOGIN_UUID=u-main REYNARD_TEST_LOGIN_EMAIL=me@example.com \
  reynard-agent-account-add --reauth main claude </dev/null >/dev/null
grep -qx "default https://claude.com/oauth/authorize" "$REYNARD_TEST_BROWSER_LOG" || fail "--reauth of the primary uses the normal browser"
[[ $(jq -r .oauthAccount.accountUuid "$parked/.claude.json") == u-main && $(claude_account) == u-events ]] ||
  fail "--reauth of the primary signs in where its login waits, leaving ~/.claude alone"

if reynard-agent-account-add --reauth nobody claude </dev/null >/dev/null 2>&1; then
  fail "--reauth of an unknown account fails"
fi
pass "--reauth signs an existing account in again where it lives"

# ------------------------------------------------------------------- cancel

# Cancelling from the panel stops a login that's waiting on the browser, right
# away, and leaves no half-made account behind.
REYNARD_TEST_LOGIN_HANGS="$test_tmp/login.pid" reynard-agent-account-add --events claude Slow </dev/null >/dev/null 2>&1 &
adding=$!
for _ in {1..40}; do
  [[ -s $test_tmp/login.pid ]] && break
  sleep 0.05
done
started=$(date +%s)
kill -TERM "$adding"
wait "$adding" || true
(( $(date +%s) - started < 3 )) || fail "cancelling stops a waiting login at once"
login_pid=$(cat "$test_tmp/login.pid")
for _ in {1..20}; do
  kill -0 "$login_pid" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "$login_pid" 2>/dev/null; then
  kill "$login_pid"
  fail "cancelling stops the login itself"
fi
[[ -z $(ls -A "$accounts/claude/.pending") ]] || fail "cancelling leaves no half-made account"
pass "cancelling a sign-in stops the login and cleans up"

# ------------------------------------------------------------------ one account

# With one account, the usage record keeps its limits at the top level, and
# the list still shows them.
solo="$test_tmp/solo"
mkdir -p "$solo/reynard/agents/usage"
echo '{"id":"claude","limits":[{"label":"Session (5-hour)","percent":0.4,"resetsAt":""}]}' >"$solo/reynard/agents/usage/claude.json"
[[ $(XDG_STATE_HOME="$solo" reynard-agent-account-list claude --json | jq -c '.[0].accounts[0].limits[0].percent') == "0.4" ]] ||
  fail "a single account's limits are listed from the record's top level"
pass "a single account's limits are listed"

# ------------------------------------------------------------- signed out

# A login that's gone is gone, whatever the registry remembered about it.
rm -f "$HOME/.codex/auth.json"
[[ $(reynard-agent-account-add --check | grep '^codex ') == "codex first" ]] ||
  fail "a signed-out primary counts as a first sign-in again" "$(reynard-agent-account-add --check)"
pass "a signed-out account no longer counts as signed in"

# --------------------------------------------------------------- refresh

# A home signed in to someone else since it was added is saved as who it is
# now, which is what the usage records name it by.
reynard-agent-account-use claude main >/dev/null
jq '.oauthAccount.emailAddress = "switched@example.com"' "$accounts/claude/events/.claude.json" >"$test_tmp/switched.json"
mv "$test_tmp/switched.json" "$accounts/claude/events/.claude.json"
reynard-agent-account-state refresh claude
[[ $(jq -r '.accounts[] | select(.id == "events") | .email' "$accounts/claude.json") == "switched@example.com" ]] ||
  fail "refresh saves who each home is signed in as now"
pass "refresh saves who each home is signed in as now"

# Signing in never installs desktop apps on its own, whether from a terminal
# or from the panel (--events).
(
  export HOME="$test_tmp/events-first-home" XDG_STATE_HOME="$test_tmp/events-first-state"
  mkdir -p "$HOME/.codex"
  REYNARD_TEST_LOGIN_UUID=acct-fast REYNARD_TEST_LOGIN_EMAIL=fast@example.com \
    reynard-agent-account-add --events codex </dev/null >"$test_tmp/events-first-output"
  grep -qx "@@reynard done Signed in to Codex." "$test_tmp/events-first-output" ||
    fail "a panel first sign-in reports done" "$(cat "$test_tmp/events-first-output")"
)
[[ ! -s $REYNARD_TEST_PKG_LOG ]] ||
  fail "signing in does not install desktop apps" "$(cat "$REYNARD_TEST_PKG_LOG" 2>/dev/null)"
pass "signing in does not install desktop apps"

# ------------------------------------------------------------ removing the primary

# In a home of its own, so the accounts above stay as they are.
(
  export HOME="$test_tmp/rm-home" XDG_STATE_HOME="$test_tmp/rm-state"
  accounts="$XDG_STATE_HOME/reynard/agents/accounts"
  : >"$REYNARD_TEST_BAR_LOG"
  mkdir -p "$HOME/.claude" "$HOME/.codex"
  echo '{"oauthAccount":{"accountUuid":"u-main","emailAddress":"me@example.com"},"theme":"dark"}' >"$HOME/.claude.json"
  echo '{"claudeAiOauth":{"refreshToken":"main"}}' >"$HOME/.claude/.credentials.json"
  echo '{}' >"$HOME/.claude/settings.json"
  REYNARD_TEST_LOGIN_UUID=u-side REYNARD_TEST_LOGIN_EMAIL=side@example.com reynard-agent-account-add claude Side </dev/null >/dev/null
  # Signing in from a terminal shows an agent a removal hid, as the panel does.
  grep -qx 'reynard.agents showAgent claude true' "$REYNARD_TEST_BAR_LOG" ||
    fail "a sign-in from a terminal shows the agent in the panel again" "$(cat "$REYNARD_TEST_BAR_LOG")"

  # Side is seated, so it takes over as primary where it is, and Main's
  # parked login goes.
  reynard-agent-account-remove claude main </dev/null >/dev/null
  [[ $(jq -c '[.accounts[] | {id, home, primary}]' "$accounts/claude.json") == '[{"id":"side","home":"","primary":true}]' ]] ||
    fail "removing the primary makes the account in ~/.claude the primary" "$(cat "$accounts/claude.json")"
  [[ $(jq -r .oauthAccount.accountUuid "$HOME/.claude.json") == u-side && ! -e $accounts/claude/.primary && ! -e $accounts/claude/side ]] ||
    fail "removing the primary deletes its login and leaves the new primary's in ~/.claude"
  ! grep -q " false$" "$REYNARD_TEST_BAR_LOG" || fail "removing one of several accounts keeps the agent on the panel"

  # An account named like another agent is still the default agent's.
  REYNARD_TEST_LOGIN_UUID=u-cursor REYNARD_TEST_LOGIN_EMAIL=cursor@example.com reynard-agent-account-add claude Cursor </dev/null >/dev/null
  # The panel names the agent outright, and means Cursor itself.
  reynard-agent-account-remove --yes --agent cursor </dev/null >/dev/null
  [[ $(jq -c '[.accounts[].id]' "$accounts/claude.json") == '["side","cursor"]' && $(cat "$REYNARD_TEST_LOGOUTS") == "cursor-agent logout" ]] ||
    fail "--agent cursor signs Cursor out and leaves the account named cursor" "$(cat "$accounts/claude.json" "$REYNARD_TEST_LOGOUTS" 2>/dev/null)"
  : >"$REYNARD_TEST_LOGOUTS"
  : >"$REYNARD_TEST_BAR_LOG"
  reynard-agent-account-remove cursor </dev/null >/dev/null
  [[ $(jq -c '[.accounts[].id]' "$accounts/claude.json") == '["side"]' && ! -s $REYNARD_TEST_LOGOUTS ]] ||
    fail "remove <name> takes the default agent's account by that name before another agent" "$(cat "$accounts/claude.json" "$REYNARD_TEST_LOGOUTS" 2>/dev/null)"

  # An account file that can't be read stops the sign-out before the login goes.
  cp "$HOME/.claude.json" "$test_tmp/claude-json"
  echo '{' >"$HOME/.claude.json"
  if reynard-agent-account-remove claude side </dev/null >/dev/null 2>&1 || [[ ! -e $HOME/.claude/.credentials.json ]]; then
    fail "an unreadable ~/.claude.json fails the removal and keeps the login"
  fi
  mv "$test_tmp/claude-json" "$HOME/.claude.json"

  # The only account left is signed out here, and everything else stays.
  reynard-agent-account-remove claude side </dev/null >/dev/null
  [[ ! -e $HOME/.claude/.credentials.json && $(jq -c '{oauthAccount, theme}' "$HOME/.claude.json") == '{"oauthAccount":null,"theme":"dark"}' && -f $HOME/.claude/settings.json ]] ||
    fail "removing the only account signs ~/.claude out and keeps the rest" "$(cat "$HOME/.claude.json")"
  grep -qx 'reynard.agents showAgent claude false' "$REYNARD_TEST_BAR_LOG" ||
    fail "removing the only account hides the agent" "$(cat "$REYNARD_TEST_BAR_LOG")"

  # Codex keeps every login in its own home, so the new primary's moves in.
  CODEX_HOME="$HOME/.codex" REYNARD_TEST_LOGIN_UUID=c-main REYNARD_TEST_LOGIN_EMAIL=me@example.com codex login >/dev/null
  REYNARD_TEST_LOGIN_UUID=c-side REYNARD_TEST_LOGIN_EMAIL=side@example.com reynard-agent-account-add codex Side </dev/null >/dev/null
  # A session started as the primary keeps its login until it quits.
  codex --hold >/dev/null 2>&1 &
  session=$!
  if reynard-agent-account-remove codex main </dev/null >/dev/null 2>&1 || [[ $(jq -r .tokens.account_id "$HOME/.codex/auth.json") != c-main ]]; then
    fail "a session running as the Codex primary blocks replacing its login"
  fi
  kill "$session"; wait "$session" 2>/dev/null || true

  # A registry that can't be saved leaves the next primary's login in its own
  # home as well, so trying again still finds it.
  STATE="$ROOT/bin/reynard-agent-account-state" python3 - <<'PY' || fail "a failed save while promoting keeps the next primary's login"
import importlib.machinery, importlib.util, json, os
loader = importlib.machinery.SourceFileLoader("state", os.environ["STATE"])
spec = importlib.util.spec_from_loader(loader.name, loader)
state = importlib.util.module_from_spec(spec)
loader.exec_module(state)

def broken_save(provider, registry):
  raise OSError("disk full")
state.save = broken_save
try:
  state.remove("codex", "main")
except OSError:
  pass
else:
  raise SystemExit("remove should fail when the registry can't be saved")
side = state.accounts_root() / "codex" / "side" / "auth.json"
assert side.is_file(), "the next primary's own home keeps its login"
assert json.loads(side.read_text())["tokens"]["account_id"] == "c-side"
PY
  reynard-agent-account-remove codex main </dev/null >/dev/null
  [[ $(jq -r .tokens.account_id "$HOME/.codex/auth.json") == c-side && ! -e $accounts/codex/side ]] ||
    fail "removing the Codex primary moves the next account's login into ~/.codex"
  [[ $(reynard-agent-account-exec codex) == "codex home=default args=" ]] || fail "Codex sessions start in ~/.codex as the new primary"
)
pass "any account can be removed, the primary handing its role on"

# ------------------------------------------------------------- Gemini (agy)

# Gemini keeps one sign-in per machine, in the keyring. An added account signs
# in with HOME set to its own home and the keyring out of reach, through the
# normal browser opened as the person; switching moves sign-ins in and out of
# the keyring and agy's file, and only while no agy runs.
(
  export HOME="$test_tmp/agy-home" XDG_STATE_HOME="$test_tmp/agy-state" REYNARD_TEST_KEYRING="$test_tmp/agy-keyring"
  mkdir -p "$HOME"
  accounts="$XDG_STATE_HOME/reynard/agents/accounts"
  live_file="$HOME/.gemini/antigravity-cli/antigravity-oauth-token"
  keyring="$REYNARD_TEST_KEYRING.antigravity"
  : >"$REYNARD_TEST_BROWSER_LOG"
  : >"$REYNARD_TEST_BROWSER_LOG.home"

  [[ $(reynard-agent-account-add --check | grep '^agy ') == "agy first" ]] || fail "a machine without Gemini adds its first account"
  REYNARD_TEST_LOGIN_UUID=g-main REYNARD_TEST_LOGIN_EMAIL=main@example.com reynard-agent-account-add agy </dev/null >/dev/null
  grep -q at-g-main "$keyring" && [[ ! -s $REYNARD_TEST_BROWSER_LOG ]] || fail "the first Gemini account signs in to the keyring, in the normal browser"
  [[ $(reynard-agent-account-add --check | grep '^agy ') == "agy additional" ]] || fail "a signed-in Gemini adds another account next"
  pass "the first Gemini account signs in where agy always looks"

  REYNARD_TEST_LOGIN_UUID=g-work REYNARD_TEST_LOGIN_EMAIL=work@example.com reynard-agent-account-add agy Work </dev/null >"$test_tmp/agy-add" 2>&1 ||
    fail "adding a second Gemini account" "$(cat "$test_tmp/agy-add")"
  grep -qx -- "https://accounts.google.com/o/oauth2/auth" "$REYNARD_TEST_BROWSER_LOG" && grep -qx "$HOME" "$REYNARD_TEST_BROWSER_LOG.home" ||
    fail "an added Gemini account signs in through the normal browser opened as the person" "$(cat "$REYNARD_TEST_BROWSER_LOG" "$REYNARD_TEST_BROWSER_LOG.home")"
  # Like any added account, it's the one agy uses next.
  grep -q at-g-work "$keyring" && grep -q at-g-work "$live_file" || fail "the added Gemini account is seated in the keyring and agy's file"
  grep -q at-g-main "$accounts/agy/.primary/.gemini/antigravity-cli/antigravity-oauth-token" && ! compgen -G "$accounts/agy/work/.gemini/antigravity-cli/antigravity-oauth-token*" >/dev/null ||
    fail "Main waits in its own home while Work is seated, and Work's sign-in is kept in one place"
  grep -qx "Gemini now uses Work." "$test_tmp/agy-add" || fail "adding says agy now uses the new account" "$(cat "$test_tmp/agy-add")"
  [[ $(reynard-agent-account-list agy --json | jq -r '.[0].accounts | map(.label + "=" + .email) | join(",")') == "Main=main@example.com,Work=work@example.com" ]] ||
    fail "both Gemini accounts are listed" "$(reynard-agent-account-list agy --json)"
  [[ -z $(reynard-agent-account-state home agy) && ! -e $REYNARD_TEST_KEYRING.antigravity-unified ]] ||
    fail "agy still starts in the person's own HOME, and no keyring entry agy doesn't use appears"
  pass "an added Gemini account signs in through the normal browser and becomes the one agy uses"

  : >"$REYNARD_TEST_BROWSER_LOG"
  : >"$REYNARD_TEST_BROWSER_LOG.home"
  REYNARD_TEST_LOGIN_UUID=g-main REYNARD_TEST_LOGIN_EMAIL=main@example.com reynard-agent-account-add --reauth :primary agy </dev/null >/dev/null
  grep -qx -- "https://accounts.google.com/o/oauth2/auth" "$REYNARD_TEST_BROWSER_LOG" && grep -qx "$HOME" "$REYNARD_TEST_BROWSER_LOG.home" ||
    fail "renewing the primary Gemini account signs in through the normal browser opened as the person" "$(cat "$REYNARD_TEST_BROWSER_LOG" "$REYNARD_TEST_BROWSER_LOG.home")"
  grep -q at-g-work "$keyring" || fail "renewing the primary Gemini account leaves the seated account alone"
  pass "renewing the primary Gemini account opens the normal browser"

  if REYNARD_TEST_LOGIN_UUID=g-work REYNARD_TEST_LOGIN_EMAIL=work@example.com reynard-agent-account-add agy Again </dev/null >/dev/null 2>&1; then
    fail "the same Google account isn't added twice"
  fi
  grep -q at-g-work "$keyring" || fail "a refused duplicate leaves the seated sign-in alone"
  pass "the same Google account isn't added twice"

  # A running agy read its sign-in when it started and keeps it, so the switch
  # goes ahead, but the account it may still be on can't be removed under it.
  (exec -a agy sleep 30) &
  running=$!
  # Ready once the child runs as agy, not after a guess at how long that takes.
  for _ in {1..100}; do
    [[ $(tr '\0' ' ' </proc/$running/cmdline 2>/dev/null) == agy* ]] && break
    sleep 0.05
  done
  [[ $(tr '\0' ' ' </proc/$running/cmdline) == agy* ]] || fail "the stand-in agy never started"
  said=$(reynard-agent-account-use agy main 2>&1) || fail "a running agy doesn't hold a Gemini switch back: $said"
  [[ $said == *"$(jq -r '."agents.runningKeepTheirs"' "$REYNARD_PATH/default/i18n/en/cli.json")"* ]] || fail "a switch past a running agy says running sessions keep their account"
  for gone in main work; do
    if reynard-agent-account-remove agy "$gone" </dev/null >/dev/null 2>&1; then
      fail "no Gemini account is removed while an agy may still use it ($gone)"
    fi
  done
  kill "$running" 2>/dev/null; wait "$running" 2>/dev/null || true
  [[ $(reynard-agent-account-state registry agy | jq '.accounts | length') == 2 ]] || fail "a refused removal keeps the account"
  pass "a running agy lets a Gemini switch through, but no removal of an account it may be on"

  grep -q at-g-main "$keyring" && grep -q at-g-main "$live_file" && grep -q at-g-work "$accounts/agy/work/.gemini/antigravity-cli/antigravity-oauth-token" ||
    fail "switching seats Main in the keyring and agy's file, and parks Work in its own home"
  reynard-agent-account-use agy work >/dev/null
  grep -q at-g-work "$keyring" || fail "switching back seats Work"
  pass "switching Gemini accounts moves sign-ins in and out of agy's one place"

  # A keyring that can't be asked, or that holds two different sign-ins, says
  # nothing sure about the seated one, so no switch overwrites it.
  # With no file beside it, a keyring that times out and then recovers must
  # not read as no sign-in.
  mv "$live_file" "$test_tmp/agy-live-file"
  for flaky in "0 1" "1 1"; do
    echo "$flaky" >"$REYNARD_TEST_KEYRING.flaky"
    if reynard-agent-account-use agy main >/dev/null 2>&1; then
      fail "a keyring that can't be asked stops a Gemini switch ($flaky)"
    fi
  done
  rm -f "$REYNARD_TEST_KEYRING.flaky"
  mv "$test_tmp/agy-live-file" "$live_file"
  echo '{"token":{"refresh_token":"rt-other"}}' >"$REYNARD_TEST_KEYRING.antigravity-unified"
  if reynard-agent-account-use agy main >/dev/null 2>&1; then
    fail "two different Gemini sign-ins in the keyring stop a switch"
  fi
  rm "$REYNARD_TEST_KEYRING.antigravity-unified"
  grep -q at-g-work "$keyring" && grep -q at-g-main "$accounts/agy/.primary/.gemini/antigravity-cli/antigravity-oauth-token" ||
    fail "a stopped Gemini switch keeps both sign-ins"
  pass "a keyring that can't be read surely stops a Gemini switch, losing nothing"

  # Entries agy's two versions signed in to the same account each, with their
  # own tokens, are one account: the switch goes ahead and keeps the fresher.
  jq -c '.token.refresh_token = "rt-g-work-again" | .token.access_token = "at-g-work-fresh" | .token.expiry = 4102444800 | .tier_display_name = "Google AI Ultra"' "$keyring" >"$REYNARD_TEST_KEYRING.antigravity-unified"
  [[ $(reynard-agent-account-list agy --json | jq -r '.[0].accounts[] | select(.active) | .email + " " + .plan') == "work@example.com Ultra" ]] ||
    fail "both entries for one account read as that account, with the plan agy names" "$(reynard-agent-account-list agy --json)"
  reynard-agent-account-use agy main >/dev/null || fail "two entries for the same Gemini account don't stop a switch"
  grep -q at-g-work-fresh "$accounts/agy/work/.gemini/antigravity-cli/antigravity-oauth-token" ||
    fail "the fresher of two entries for the same account is the one kept"
  reynard-agent-account-use agy work >/dev/null
  pass "two entries for the same Gemini account switch as one, keeping the fresher"

  # A Claude account named agy before Gemini had accounts is still the one
  # `remove agy` means while Claude is the default.
  mkdir -p "$accounts/claude/agy"
  jq -n --arg home "$accounts/claude/agy" '{active: "main", accounts: [{id: "main", label: "Main", home: "", primary: true}, {id: "agy", label: "Agy", home: $home, primary: false}]}' >"$accounts/claude.json"
  REYNARD_TEST_DEFAULT_AGENT=claude reynard-agent-account-remove agy </dev/null >/dev/null
  [[ ! -e $accounts/claude/agy ]] && [[ $(reynard-agent-account-state registry agy | jq '.accounts | length') == 2 ]] ||
    fail "remove agy forgets the default agent's account of that name, not Gemini's"
  pass "an account named agy is still removed by its name"

  # Removing the seated account seats the other first.
  reynard-agent-account-remove agy work </dev/null >/dev/null
  [[ ! -e $accounts/agy/work ]] && grep -q at-g-main "$keyring" || fail "removing the seated Gemini account seats the other first"
  reynard-agent-account-remove agy </dev/null >/dev/null
  [[ ! -e $keyring && ! -e $live_file ]] || fail "removing the last Gemini account signs agy out here"
  pass "Gemini accounts are removed like any other"

  # Each Claude account has a profile of its own in the desktop app. The one it
  # opens by itself is never touched, whatever happens to the accounts.
  app="$HOME/.var/app/com.anthropic.ClaudeDesktop/config/Claude" profiles="$accounts/claude/.desktop"
  mkdir -p "$HOME/.claude" "$app" "$accounts/claude/work" "$profiles/work"
  echo '{"oauthAccount":{"accountUuid":"u-main","emailAddress":"main@example.com"}}' >"$HOME/.claude.json"
  echo '{"claudeAiOauth":{"refreshToken":"main"}}' >"$HOME/.claude/.credentials.json"
  echo '{"oauthAccount":{"accountUuid":"u-work","emailAddress":"work@example.com"}}' >"$accounts/claude/work/.claude.json"
  echo '{"claudeAiOauth":{"refreshToken":"work"}}' >"$accounts/claude/work/.credentials.json"
  echo main-profile >"$app/marker"
  echo work-profile >"$profiles/work/marker"
  jq -n --arg home "$accounts/claude/work" \
    '{active: "work", seated: "main", accounts: [{id: "main", label: "Main", home: "", primary: true, email: "main@example.com"}, {id: "work", label: "Work", home: $home, primary: false, email: "work@example.com"}]}' \
    >"$accounts/claude.json"
  profile_of() { reynard-agent-account-state desktop claude "$1" | jq -r .desktopDir; }
  [[ -z $(profile_of main) && $(profile_of work) == "$profiles/work" ]] || fail "an added Claude account gets a desktop profile of its own"

  # Electron can join its command line into one string.
  for joined in false true; do
    if [[ $joined == "true" ]]; then
      (exec -a "claude-desktop --user-data-dir=$profiles/work" sleep 30) &
    else
      python3 -c 'import time; time.sleep(30)' "--user-data-dir=$profiles/work" &
    fi
    holder=$!
    sleep 0.2
    if reynard-agent-account-remove claude work </dev/null >/dev/null 2>&1; then
      kill "$holder"
      fail "an account whose desktop app is open is not removed (joined command line: $joined)"
    fi
    kill "$holder"
    wait "$holder" 2>/dev/null || true
  done

  reynard-agent-account-rename claude work Day >/dev/null
  [[ $(profile_of day) == "$profiles/work" ]] || fail "a renamed account keeps its desktop profile"
  reynard-agent-account-use claude day >/dev/null
  reynard-agent-account-remove claude main </dev/null >/dev/null
  [[ $(<"$app/marker") == "main-profile" && $(profile_of day) == "$profiles/work" && $(<"$profiles/work/marker") == "work-profile" ]] ||
    fail "the account that takes over keeps its own desktop profile"
  reynard-agent-account-remove claude day </dev/null >/dev/null
  [[ ! -e $profiles/work ]] || fail "an account's desktop profile goes with it"

  jq -n '{active: "main", seated: "main", accounts: [{id: "main", label: "Main", home: "", primary: true, email: "main@example.com"}]}' >"$accounts/claude.json"
  echo '{"oauthAccount":{"accountUuid":"u-main","emailAddress":"main@example.com"}}' >"$HOME/.claude.json"
  echo '{"claudeAiOauth":{"refreshToken":"main"}}' >"$HOME/.claude/.credentials.json"
  reynard-agent-account-remove claude main </dev/null >/dev/null
  [[ $(<"$app/marker") == "main-profile" && -n $(profile_of main) ]] || fail "whoever signs in next does not land in the removed account's desktop app"
  pass "each Claude account keeps a desktop profile of its own"

  # The desktop app needs a sign-in of its own, so a first one says so up front
  # and its notification becomes the way on to the app. An app that is signed in
  # already leaves the usual one, and a sign-in that fails takes its own down.
  two="$test_tmp/two"
  mkdir -p "$two/bin"
  printf '#!/bin/bash\nif [[ $1 == "--software" ]]; then echo claude-desktop; else echo com.anthropic.ClaudeDesktop; fi\n' >"$two/bin/reynard-agent-app-id"
  printf '#!/bin/bash\nprintf "dock %%s\\n" "$*" >>"$REYNARD_TEST_NOTIFICATIONS"\n' >"$two/bin/reynard-dock"
  printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"$REYNARD_TEST_NOTIFICATIONS"\n[[ $1 != -p ]] || echo 7\n' >"$two/bin/reynard-notification-send"
  printf '#!/bin/bash\nprintf "shell %%s\\n" "$*" >>"$REYNARD_TEST_NOTIFICATIONS"\n' >"$two/bin/reynard-shell"
  chmod +x "$two/bin/"*
  first_sign_in() {
    local cookies="$two/$1/.var/app/com.anthropic.ClaudeDesktop/config/Claude"
    : >"$notifications"
    mkdir -p "$two/$1/.claude" "$cookies"
    [[ -z ${3:-} ]] || sqlite3 "$cookies/Cookies" "CREATE TABLE cookies (name TEXT); INSERT INTO cookies VALUES ('$3')"
    env -u XDG_CONFIG_HOME HOME="$two/$1" XDG_STATE_HOME="$two/$1/state" PATH="$two/bin:$PATH" REYNARD_TEST_LOGIN_UUID="$2" \
      REYNARD_TEST_LOGIN_EMAIL=two@example.com reynard-agent-account-add --events claude </dev/null >/dev/null 2>&1
  }
  first_sign_in out u-two ajs_anonymous_id || fail "a first Claude sign-in with the app signed out finishes"
  [[ $(head -1 "$notifications") == "-p "* ]] && grep -q -- "^-r 7 .*--action .* reynard-agent-desktop claude --action .* reynard-agent --agent claude" "$notifications" &&
    grep -qx "dock pin com.anthropic.ClaudeDesktop" "$notifications" ||
    fail "the first sign-in leads on to the desktop app, and keeps it in the dock" "$(<"$notifications")"
  first_sign_in in u-two sessionKey || fail "a first Claude sign-in with the app signed in finishes"
  if grep -qE -- "^-p |^-r 7 " "$notifications"; then fail "a desktop app that is signed in needs no second step" "$(<"$notifications")"; fi
  if first_sign_in failed ""; then fail "a sign-in that doesn't finish fails"; fi
  grep -qx "shell -q notifications dismissId 7" "$notifications" || fail "a failed sign-in takes its notification down" "$(<"$notifications")"
  pass "a first Claude sign-in leads on to the desktop app's"
)
