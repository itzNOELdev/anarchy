#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"
unset PI_CODING_AGENT_DIR OPENCODE_CONFIG_DIR COPILOT_HOME QWEN_HOME MINIMAX_DATA_DIR

test_tmp=$(mktemp -d)
trap 'rm -rf "$test_tmp"' EXIT

mock_bin="$test_tmp/bin"
test_home="$test_tmp/home"
agent_file="$test_home/.config/reynard/defaults/agent"
notification_history="$test_tmp/notification-history"
agent_open_log="$test_tmp/agent-open"
launch_log="$test_tmp/launch"
inline_log="$test_tmp/inline"
install_log="$test_tmp/install"
install_history="$test_tmp/install-history"
stub_log="$test_tmp/stubs"
terminal_log="$test_tmp/terminal"
menu_log="$test_tmp/menu"
muse_login_log="$test_tmp/muse-login"
clipboard_log="$test_tmp/clipboard"
mkdir -p "$mock_bin" "$test_home"

cat >"$mock_bin/reynard-install-chromium-claude" <<'SH'
#!/bin/bash
echo claude-extension >>"$REYNARD_TEST_STUB_LOG"
if [[ ${REYNARD_TEST_EXTENSION_FAIL:-false} == "true" ]]; then
  echo "Extension installation failed" >&2
  exit 1
fi
SH

cat >"$mock_bin/reynard-notification-send" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >>"$REYNARD_TEST_NOTIFICATION_HISTORY"
SH

cat >"$mock_bin/wl-copy" <<'SH'
#!/bin/bash
cat >"$REYNARD_TEST_CLIPBOARD"
SH

cat >"$mock_bin/reynard-cmd-missing" <<'SH'
#!/bin/bash
[[ $1 == ${REYNARD_TEST_MISSING_COMMAND:-} ]]
SH

cat >"$mock_bin/reynard-launch-tui" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_AGENT_LAUNCH_LOG"
SH

cat >"$mock_bin/reynard-launch-floating-terminal-with-presentation" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_AGENT_TERMINAL_LOG"
SH

cat >"$mock_bin/opencode" <<'SH'
#!/bin/bash
printf '%s\0' opencode "$@" >"$REYNARD_TEST_AGENT_INLINE_LOG"
SH

cat >"$mock_bin/pi" <<'SH'
#!/bin/bash
printf '%s\0' pi "$@" >"$REYNARD_TEST_AGENT_INLINE_LOG"
SH

cat >"$mock_bin/reynard-software" <<'SH'
#!/bin/bash
op=${1:-}
agent=${2:-}
printf '%s\n' "$*" >>"$REYNARD_TEST_INSTALL_HISTORY"
case "$op" in
detect)
  if [[ $agent == "openclaw" ]]; then
    [[ ${REYNARD_TEST_OPENCLAW_INSTALLED:-false} == "true" ]]
    exit
  fi
  [[ ${REYNARD_TEST_AGENT_INSTALLED:-false} == "true" ]]
  ;;
status)
  jq -e --arg id "$agent" 'any(.[]; .id == $id)' "$REYNARD_PATH/default/reynard/software.json" >/dev/null || exit 1
  if [[ $agent == "openclaw" ]]; then
    [[ ${REYNARD_TEST_OPENCLAW_INSTALLED:-false} == "true" ]] && echo "installed (installer)" || echo "not installed"
  else
    [[ ${REYNARD_TEST_AGENT_INSTALLED:-false} == "true" ]] && echo "installed (installer)" || echo "not installed"
  fi
  ;;
install)
  if [[ $agent == "openclaw" ]]; then
    printf 'software install openclaw\n' >>"$REYNARD_TEST_STUB_LOG"
  else
    printf '%s\0' "$agent" >"$REYNARD_TEST_INSTALL_LOG"
  fi
  [[ ${REYNARD_TEST_INSTALL_FAIL:-false} != "true" ]]
  ;;
remove)
  exec "$REYNARD_PATH/bin/reynard-software" "$@"
  ;;
*)
  exit 1
  ;;
esac
SH

cat >"$mock_bin/reynard-menu" <<'SH'
#!/bin/bash
printf '%s\0' "$@" >"$REYNARD_TEST_AGENT_MENU_LOG"
SH

cat >"$mock_bin/reynard-pkg-add" <<'SH'
#!/bin/bash
echo "Agents install through reynard-software" >&2
exit 1
SH
ln -s reynard-pkg-add "$mock_bin/reynard-pkg-aur-add"

cat >"$mock_bin/muse" <<'SH'
#!/bin/bash
if [[ ${1:-} == "login" ]]; then
  printf 'muse %s\n' "$*" >>"$REYNARD_TEST_MUSE_LOGIN_LOG"
else
  printf '%s\0' muse "$@" >"$REYNARD_TEST_AGENT_INLINE_LOG"
fi
SH

cat >"$mock_bin/reynard-test-noop" <<'SH'
#!/bin/bash
exit 0
SH

cat >"$mock_bin/sudo" <<'SH'
#!/bin/bash
exec "$@"
SH

for command in gum hyprctl reynard-webapp-remove-all reynard-tui-remove-all reynard-pkg-drop; do
  ln -s reynard-test-noop "$mock_bin/$command"
done

chmod +x "$mock_bin"/*

export HOME="$test_home"
export PATH="$mock_bin:$ROOT/bin:$PATH"
export REYNARD_TEST_NOTIFICATION_HISTORY="$notification_history"
export REYNARD_TEST_AGENT_OPEN_LOG="$agent_open_log"
export REYNARD_TEST_AGENT_LAUNCH_LOG="$launch_log"
export REYNARD_TEST_AGENT_INLINE_LOG="$inline_log"
export REYNARD_TEST_INSTALL_LOG="$install_log"
export REYNARD_TEST_INSTALL_HISTORY="$install_history"
export REYNARD_TEST_STUB_LOG="$stub_log"
export REYNARD_TEST_AGENT_TERMINAL_LOG="$terminal_log"
export REYNARD_TEST_AGENT_MENU_LOG="$menu_log"
export REYNARD_TEST_MUSE_LOGIN_LOG="$muse_login_log"
export REYNARD_TEST_CLIPBOARD="$clipboard_log"
export REYNARD_PATH="$ROOT"


[[ -z $(reynard-default-agent) ]] || fail "default agent is unset until one is chosen"
pass "default agent is unset until one is chosen"

: >"$launch_log"
if reynard-agent >"$test_tmp/no-agent-output" 2>&1; then
  fail "agent launcher refuses to launch without a default"
fi
grep -Fq "Choose default agent with" "$test_tmp/no-agent-output" ||
  fail "agent launcher explains that no default is set"
[[ ! -s $launch_log ]] || fail "agent launcher starts nothing without a default"
pass "agent launcher refuses to launch without a default"

# A provider with no harness of its own opens in OpenCode on the model its
# usage record has used most, under the id OpenCode lists it by rather than the
# record's short name for it, and on the one OpenCode last used there when it
# still lists it.
provider_bin="$test_tmp/provider-bin"
mkdir -p "$provider_bin" "$test_tmp/provider-state/reynard/agents/usage" "$test_tmp/provider-state/opencode"
cat >"$provider_bin/opencode" <<'SH'
#!/bin/bash
if [[ $1 == "models" ]]; then
  printf '%s\n' "openrouter/other" "fireworks-ai/accounts/fireworks/models/kimi-k3" "fireworks-ai/accounts/fireworks/models/deepseek-v4p1-flash"
else
  printf '%s\0' opencode "$@" >"$REYNARD_TEST_AGENT_INLINE_LOG"
fi
SH
chmod +x "$provider_bin/opencode"
echo '{"modelUsage":{"kimi-k3":{"inputTokens":5},"deepseek-v4.1-flash":{"inputTokens":3,"cacheReadInputTokens":9}}}' \
  >"$test_tmp/provider-state/reynard/agents/usage/fireworks.json"
: >"$launch_log"
PATH="$provider_bin:$PATH" XDG_STATE_HOME="$test_tmp/provider-state" reynard-agent --provider fireworks
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == *'OPENCODE_CONFIG_CONTENT={"model":"fireworks-ai/accounts/fireworks/models/deepseek-v4p1-flash"}'*"opencode --auto --standalone" ]] ||
  fail "agent launcher opens a provider in OpenCode on its most-used model: ${launch_args[*]}"
pass "agent launcher opens a provider in OpenCode on its most-used model"

echo '{"recent":[{"providerID":"openrouter","modelID":"other"},{"providerID":"fireworks-ai","modelID":"accounts/fireworks/models/kimi-k3"}]}' \
  >"$test_tmp/provider-state/opencode/model.json"
: >"$launch_log"
PATH="$provider_bin:$PATH" XDG_STATE_HOME="$test_tmp/provider-state" reynard-agent --provider fireworks
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == *'"model":"fireworks-ai/accounts/fireworks/models/kimi-k3"'* ]] ||
  fail "agent launcher reopens a provider on the model OpenCode last used there: ${launch_args[*]}"
pass "agent launcher reopens a provider on the model last used there"

# --pick is for callers with nowhere to show an error, where stderr nobody sees
# would make them look broken. It opens the agents panel to set one up instead.
: >"$launch_log"
printf '#!/bin/bash
printf "%%s" "$*" >"$REYNARD_TEST_SHELL_LOG"
' >"$mock_bin/reynard-shell"
chmod +x "$mock_bin/reynard-shell"
REYNARD_TEST_SHELL_LOG="$test_tmp/shell" reynard-agent --pick
[[ $(<"$test_tmp/shell") == "reynard.agents open" ]] ||
  fail "--pick opens the agents panel when none is set" "$(<"$test_tmp/shell")"
[[ ! -s $launch_log ]] || fail "--pick starts nothing when no agent is set"
pass "--pick opens the agents panel when none is set"

# The agents panel starts the chosen agent itself, so a prompt waits on the clipboard.
: >"$clipboard_log"
: >"$notification_history"
REYNARD_TEST_SHELL_LOG="$test_tmp/shell" reynard-agent --pick --prompt "Diagnose this crash"
rm "$mock_bin/reynard-shell"
[[ $(<"$clipboard_log") == "Diagnose this crash" ]] || fail "a prompt is kept on the clipboard while an agent is chosen"
grep -q "Choose an agent for this task" "$notification_history" || fail "choosing an agent for a prompt says where the prompt went"
[[ ! -s $launch_log ]] || fail "a prompt starts nothing before an agent is chosen"
pass "a prompt is kept on the clipboard while an agent is chosen"

source "$ROOT/default/shell/common/aliases"
[[ $(alias a) == "alias a='\"\$REYNARD_PATH/bin/reynard-agent\" --inline'" ]] ||
  fail "terminal alias launches the default agent inline"
pass "terminal alias launches the default agent inline"

grep -Fq 'o.bind("SUPER + SHIFT + CTRL + A", "Agent", "reynard-agent --pick")' \
  "$ROOT/default/hypr/bindings/utilities.lua" ||
  fail "agent launcher has a keyboard shortcut"
pass "agent launcher has a keyboard shortcut"

cat >"$mock_bin/reynard-agent" <<'SH'
#!/bin/bash
printf '%s\0' reynard-agent "$@" >"$REYNARD_TEST_AGENT_OPEN_LOG"
SH
chmod +x "$mock_bin/reynard-agent"
hash -r

declare -A expected_agents=(
  [pi]="pi"
  [omp]="omp"
  [oh-my-pi]="omp"
  [opencode]="opencode"
  [open-code]="opencode"
  [ori]="ori"
  [openrouter]="ori"
  [claude]="claude"
  [claude-code]="claude"
  [codex]="codex"
  [crush]="crush"
  [grok]="grok"
  [agy]="agy"
  [antigravity]="agy"
  [antigravity-cli]="agy"
  [gemini]="agy"
  [gemini-cli]="agy"
  [copilot]="copilot"
  [github-copilot]="copilot"
  [kimi]="kimi"
  [kimi-code]="kimi"
  [qwen]="qwen"
  [qwen-code]="qwen"
  [dsh]="dsh"
  [deepseek]="dsh"
  [deepseek-harness]="dsh"
  [mcode]="mcode"
  [minimax-code]="mcode"
  [minimax]="mcode"
  [freebuff]="freebuff"
  [kilo]="kilo"
  [kilocode]="kilo"
  [kilo-code]="kilo"
  [devin]="devin"
  [devin-cli]="devin"
  [amp]="amp"
  [ampcode]="amp"
  [cursor]="cursor-agent"
  [cursor-agent]="cursor-agent"
  [muse]="muse"
  [muse-code]="muse"
  [musecode]="muse"
)

for selection in "${!expected_agents[@]}"; do
  expected=${expected_agents[$selection]}
  : >"$agent_open_log"
  : >"$stub_log"
  : >"$install_log"
  REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent "$selection"
  [[ $(reynard-default-agent) == "$expected" ]] || fail "default agent canonicalizes $selection"

  # The extension comes with signing in to a Claude subscription, not with
  # choosing a default.
  ! grep -qx claude-extension "$stub_log" || fail "selecting $selection does not install the Claude extension"

  [[ ! -s $install_log ]] || fail "selecting an installed $selection installs nothing"

  mapfile -d '' -t agent_open_args <"$agent_open_log"
  [[ ${#agent_open_args[@]} == 1 && ${agent_open_args[0]} == "reynard-agent" ]] ||
    fail "default agent opens $selection after selecting it"

  launcher="$test_home/.local/share/applications/reynard-agent-$expected.desktop"
  grep -qx "Exec=reynard-agent --agent $expected --app-id=org.reynard.$expected" "$launcher" 2>/dev/null ||
    fail "installing $expected adds a launcher that starts it"
  icon=$(sed -n 's/^Icon=//p' "$launcher")
  [[ -f $ROOT/icons/papercraft/$icon.svg.tpl && -f $ROOT/applications/icons/$icon.png ]] ||
    fail "the $expected launcher's icon is in the icon sets"
done
pass "default agent selects and opens every supported provider and alias"
pass "each installed harness gets a launcher with its icon in the icon sets"
[[ -f $agent_file && ! -e $test_home/.local/state/reynard/defaults/agent ]] ||
  fail "default agent stores its selection in Reynard user config"
pass "default agent stores its selection in Reynard user config"

# The agents panel's star selects without opening, and only what is installed.
: >"$agent_open_log"
REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent --select codex
[[ $(reynard-default-agent) == "codex" && ! -s $agent_open_log ]] || fail "--select makes an agent the default without opening it"
pass "--select makes an installed agent the default without opening it"

# Starring a subscription whose CLI isn't installed here installs it in a
# terminal first; the default changes only once it's there.
: >"$terminal_log"
REYNARD_TEST_AGENT_INSTALLED=false reynard-default-agent --select claude
[[ $(tr '\0' ' ' <"$terminal_log") == "reynard-software install claude && reynard-default-agent --select claude " ]] ||
  fail "--select installs a missing CLI in a terminal" "$(tr '\0' ' ' <"$terminal_log")"
[[ $(reynard-default-agent) == "codex" ]] || fail "--select leaves the default until the CLI is installed"
pass "--select installs a missing CLI before making it the default"

REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent pi
: >"$notification_history"
: >"$agent_open_log"
: >"$terminal_log"
reynard-default-agent github-copilot
mapfile -d '' -t terminal_args <"$terminal_log"
[[ ${terminal_args[0]} == "reynard-default-agent" && ${terminal_args[1]} == "--install" && ${terminal_args[2]} == "copilot" ]] ||
  fail "missing agent installation opens in a terminal"
[[ ! -s $notification_history ]] || fail "missing agent installation skips notifications"
[[ ! -s $agent_open_log ]] || fail "missing agent installation waits to open the agent"
[[ $(reynard-default-agent) == "pi" ]] || fail "missing agent installation waits to change the selection"

reynard-default-agent --install github-copilot >"$test_tmp/install-output"
[[ $(tr '\0' ' ' <"$install_log") == "copilot " ]] || fail "visible agent installation installs the agent"
[[ $(reynard-default-agent) == "copilot" ]] || fail "visible agent installation changes the selection after the install succeeds"
[[ ! -s $notification_history ]] || fail "visible agent installation leaves progress to the terminal"
[[ $(<"$test_tmp/install-output") == $'\033[2J\033[3J\033[H' ]] ||
  fail "visible agent installation clears its terminal before opening the agent"
mapfile -d '' -t agent_open_args <"$agent_open_log"
[[ ${#agent_open_args[@]} == 2 && ${agent_open_args[0]} == "reynard-agent" && ${agent_open_args[1]} == "--inline" ]] ||
  fail "newly installed agent opens in the installation terminal"
pass "missing agents install visibly and open in the same terminal"

rm "$mock_bin/hyprctl"
cat >"$mock_bin/hyprctl" <<SH
#!/bin/bash
if [[ \$1 == "clients" ]]; then
  echo '[{"pid": $$, "address": "0xc0ffee", "workspace": {"name": "special:qconsole"}}]'
else
  printf '%s\n' "\$*" >>"$test_tmp/dispatch"
fi
SH
chmod +x "$mock_bin/hyprctl"
: >"$agent_open_log"
reynard-default-agent --install github-copilot >/dev/null
[[ ! -s $agent_open_log ]] || fail "an install from the Quake console leaves its floating terminal"
grep -qF 'hl.dsp.exec_cmd("reynard-agent", { workspace = "special:qconsole silent" })' "$test_tmp/dispatch" ||
  fail "an install from the Quake console opens the agent tiled in the console"
grep -qF 'window = "address:0xc0ffee"' "$test_tmp/dispatch" ||
  fail "an install from the Quake console closes its floating terminal"
pass "an agent installed from the Quake console opens tiled in the console"

# A terminal serving every window from one process matches them all by PID, so
# the installer names its own window. The mock applies whatever title the
# installer printed to the console window alone, as the terminal would.
cat >"$mock_bin/hyprctl" <<SH
#!/bin/bash
if [[ \$1 == "clients" ]]; then
  title=\$(grep -ao 'reynard-default-agent-[0-9]*' "$test_tmp/installer-tty" 2>/dev/null | head -n1)
  echo "[{\"pid\": $$, \"address\": \"0xdead\", \"title\": \"shell\", \"workspace\": {\"name\": \"1\"}},
        {\"pid\": $$, \"address\": \"0xc0ffee\", \"title\": \"\$title\", \"workspace\": {\"name\": \"special:qconsole\"}}]"
else
  printf '%s\n' "\$*" >>"$test_tmp/dispatch"
fi
SH
: >"$test_tmp/dispatch"
: >"$agent_open_log"
reynard-default-agent --install github-copilot >"$test_tmp/installer-tty"
[[ ! -s $agent_open_log ]] || fail "an install from a shared terminal process leaves its floating terminal"
grep -qF 'window = "address:0xc0ffee"' "$test_tmp/dispatch" ||
  fail "an install from a shared terminal process closes its own window"
! grep -qF 'address:0xdead' "$test_tmp/dispatch" ||
  fail "an install from a shared terminal process leaves the terminal's other windows alone"
rm "$mock_bin/hyprctl"
ln -s reynard-test-noop "$mock_bin/hyprctl"
pass "an install from a terminal sharing one process across windows finds its own window"

: >"$notification_history"
: >"$agent_open_log"
: >"$terminal_log"
REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent github-copilot
[[ ! -s $terminal_log ]] || fail "installed agent selection skips the terminal"
[[ ! -s $notification_history ]] || fail "installed agent selection skips notifications"
mapfile -d '' -t agent_open_args <"$agent_open_log"
[[ ${#agent_open_args[@]} == 1 && ${agent_open_args[0]} == "reynard-agent" ]] ||
  fail "installed agent opens in a new terminal after selection"
pass "installed agents select and open without notifications"

: >"$agent_open_log"
if reynard-default-agent unsupported >"$test_tmp/invalid-output" 2>&1; then
  fail "default agent rejects unsupported providers"
fi
grep -F "Usage: reynard-default-agent" "$test_tmp/invalid-output" >/dev/null ||
  fail "default agent explains supported providers"
[[ $(reynard-default-agent) == "copilot" ]] || fail "invalid selection preserves the current default agent"
[[ ! -s $agent_open_log ]] || fail "invalid selection does not open an agent"
pass "default agent rejects unsupported providers without changing the selection"

# --installed answers for one harness, as the launcher migration asks it,
# without selecting, installing or opening anything.
: >"$agent_open_log"
: >"$terminal_log"
REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent --installed kilo || fail "--installed reports an installed harness"
if REYNARD_TEST_AGENT_INSTALLED=false reynard-default-agent --installed kilo; then
  fail "--installed reports a missing harness"
fi
[[ $(reynard-default-agent) == "copilot" && ! -s $agent_open_log && ! -s $terminal_log ]] ||
  fail "--installed selects, installs and opens nothing"
pass "--installed tells whether a harness is installed and changes nothing"

: >"$notification_history"
: >"$agent_open_log"
if REYNARD_TEST_INSTALL_FAIL=true reynard-default-agent --install codex >"$test_tmp/install-failure-output" 2>&1; then
  fail "default agent rejects a failed installation"
fi
[[ $(reynard-default-agent) == "copilot" ]] || fail "failed installation preserves the current default agent"
grep -F "Could not install Codex" "$test_tmp/install-failure-output" >/dev/null ||
  fail "default agent reports a failed installation in the terminal"
[[ ! -s $notification_history ]] || fail "failed visible agent installation skips notifications"
[[ ! -s $agent_open_log ]] || fail "failed installation does not open an agent"
pass "default agent opens only after the agent installs"

# Muse follows the shared installation and launch path.
: >"$notification_history"
: >"$agent_open_log"
: >"$terminal_log"
reynard-default-agent muse
mapfile -d '' -t terminal_args <"$terminal_log"
[[ ${terminal_args[0]} == "reynard-default-agent" && ${terminal_args[1]} == "--install" && ${terminal_args[2]} == "muse" ]] ||
  fail "missing Muse installation opens in a terminal"
[[ ! -s $notification_history ]] || fail "missing Muse installation skips notifications"
[[ ! -s $agent_open_log ]] || fail "missing Muse installation waits to open the agent"
[[ $(reynard-default-agent) == "copilot" ]] || fail "missing Muse installation waits to change the selection"

if REYNARD_TEST_INSTALL_FAIL=true reynard-default-agent --install muse >"$test_tmp/muse-install-failure-output" 2>&1; then
  fail "missing Muse rejects a failed installation"
fi
[[ $(reynard-default-agent) == "copilot" ]] || fail "failed Muse installation preserves the current default"
[[ ! -s $muse_login_log && ! -s $agent_open_log ]] || fail "failed Muse installation skips login and launch"
grep -F "Could not install Muse Code" "$test_tmp/muse-install-failure-output" >/dev/null ||
  fail "failed Muse installation says so"
pass "failed Muse installation preserves the selection and skips login"

: >"$terminal_log"
: >"$muse_login_log"
: >"$agent_open_log"
REYNARD_TEST_AGENT_INSTALLED=true reynard-default-agent muse-code
[[ ! -s $terminal_log ]] || fail "installed Muse selection skips the terminal"
[[ ! -s $muse_login_log ]] || fail "installed Muse selection skips the login"
[[ $(reynard-default-agent) == "muse" ]] || fail "default agent canonicalizes muse-code"
mapfile -d '' -t agent_open_args <"$agent_open_log"
[[ ${#agent_open_args[@]} == 1 && ${agent_open_args[0]} == "reynard-agent" ]] ||
  fail "installed Muse opens in a new terminal after selection"
pass "installed Muse selects and opens directly"

rm "$mock_bin/reynard-agent"
hash -r

# The launches below run agents that are installed.
export REYNARD_TEST_AGENT_INSTALLED=true

assert_launched() {
  local agent=$1
  local description=$2
  shift 2
  # Every agent window launches under the same app-id, whichever agent is
  # default, so window rules and themes see one class for all of them.
  local expected=(--app-id=org.reynard.agent "$@")
  # Antigravity sets no window title of its own, so the launcher names it.
  [[ $agent == "agy" ]] && expected=(--app-id=org.reynard.agent "--title=◆ Antigravity" "$@")

  mapfile -d '' -t actual <"$launch_log"

  (( ${#actual[@]} == ${#expected[@]} )) ||
    fail "$agent launch $description" "expected: ${expected[*]}\nactual: ${actual[*]}"

  for ((index = 0; index < ${#expected[@]}; index++)); do
    case ${actual[$index]} in
    "${expected[$index]}") ;;
    *) fail "$agent launch $description" "expected: ${expected[*]}\nactual: ${actual[*]}" ;;
    esac
  done
}

assert_launch() {
  local agent=$1
  shift

  printf '%s\n' "$agent" >"$agent_file"
  reynard-agent-prompt "Review this" project
  assert_launched "$agent" "forwards the interactive prompt" "$@"
}

assert_bypass() {
  local agent=$1
  shift

  printf '%s\n' "$agent" >"$agent_file"
  reynard-agent
  assert_launched "$agent" "skips permission prompts" "$@"
}

assert_launch pi pi "Review this project"
assert_launch omp omp --auto-approve -- "Review this project"
assert_launch opencode opencode --auto --prompt "Review this project"
assert_launch ori ori code --interactive --prompt "Review this project"
assert_launch claude env -u CLAUDE_CONFIG_DIR REYNARD_AGENT_CLAUDE_HOME= claude --permission-mode auto -- "Review this project"
assert_launch codex env -u CODEX_HOME REYNARD_AGENT_CODEX_HOME= codex --approve-for-me -- "Review this project"
assert_launch muse muse --approval-mode never -- "Review this project"
assert_launch crush crush run "Review this project"
assert_launch grok env -u GROK_HOME REYNARD_AGENT_GROK_HOME= grok --permission-mode bypassPermissions -- "Review this project"
assert_launch cursor-agent cursor-agent --yolo --trust agent -- "Review this project"
assert_launch hermes env -u HERMES_SESSION_SOURCE hermes chat --yolo --tui "--query=Review this project"
assert_launch agy agy --dangerously-skip-permissions --prompt-interactive "Review this project"
assert_launch copilot copilot --allow-all --interactive "Review this project"
assert_launch kimi kimi --prompt "Review this project"
assert_launch qwen qwen --yolo "--prompt-interactive=Review this project"
printf '%s\n' qwen >"$agent_file"
reynard-agent-prompt '-n --help; echo literal'
assert_launched qwen "keeps an option-like prompt literal" qwen --yolo "--prompt-interactive=-n --help; echo literal"
# DSH's browser UI takes no prompt, and its headless profile would run one with
# full access in a window that closes with the answer.
: >"$notification_history"
printf '%s\n' dsh >"$agent_file"
reynard-agent-prompt '-n --help; echo literal'
assert_launched dsh "opens its browser UI for a prompt" env DSH_PERMISSION_MODE=danger-full-access dsh web
[[ $(<"$clipboard_log") == '-n --help; echo literal' ]] || fail "DSH launcher puts the prompt on the clipboard"
mapfile -d '' -t notification_args <"$notification_history"
[[ ${notification_args[*]} == *"DeepSeek Harness takes no starting prompt"* ]] || fail "DSH launcher says where the prompt went"
assert_launch mcode mcode -- "Review this project"
: >"$notification_history"
assert_launch freebuff freebuff
assert_launch kilo kilo --auto "--prompt=Review this project"
assert_launch devin devin --permission-mode dangerous --respect-workspace-trust false -- "Review this project"
assert_launch amp bash -c 'printf "%s\n" "$1" | exec "$0" --dangerously-allow-all' amp "Review this project"
[[ $(<"$clipboard_log") == "Review this project" ]] || fail "Freebuff launcher puts the prompt on the clipboard"
mapfile -d '' -t notification_args <"$notification_history"
[[ ${notification_args[*]} == *"Freebuff takes no starting prompt"* ]] || fail "Freebuff launcher says where the prompt went"
pass "agent launcher adapts initial prompts for every supported agent"

literal_muse_prompt=$'--disable-sandbox !Crash {$(touch must-not-run)}\ntrailing\\ '
printf '%s\n' "muse" >"$agent_file"
reynard-agent-prompt "$literal_muse_prompt"
assert_launched muse "separates prompt text from options" muse --approval-mode never -- "$literal_muse_prompt"
pass "Muse receives option-like prompts as one literal argument"

literal_hermes_prompt=$' --help !Crash /quit {$(touch must-not-run)}\ntrailing\\ '
printf '%s\n' "hermes" >"$agent_file"
reynard-agent-prompt "$literal_hermes_prompt"
assert_launched hermes "binds its literal initial prompt" env -u HERMES_SESSION_SOURCE \
  hermes chat --yolo --tui "--query=$literal_hermes_prompt"
pass "Hermes receives prompted launches as one literal query argument"

assert_bypass pi pi
assert_bypass omp omp --auto-approve
assert_bypass opencode opencode --auto
assert_bypass ori ori code
assert_bypass claude env -u CLAUDE_CONFIG_DIR REYNARD_AGENT_CLAUDE_HOME= claude --permission-mode auto
assert_bypass codex env -u CODEX_HOME REYNARD_AGENT_CODEX_HOME= codex --approve-for-me
assert_bypass muse muse --approval-mode never
assert_bypass crush crush --yolo
assert_bypass grok env -u GROK_HOME REYNARD_AGENT_GROK_HOME= grok --permission-mode bypassPermissions
assert_bypass cursor-agent cursor-agent --yolo --trust
assert_bypass hermes hermes --yolo
assert_bypass agy agy --dangerously-skip-permissions
assert_bypass copilot copilot --allow-all
assert_bypass kimi kimi --yolo
assert_bypass qwen qwen --yolo
assert_bypass dsh env DSH_PERMISSION_MODE=danger-full-access dsh web
assert_bypass mcode mcode
: >"$clipboard_log"
: >"$notification_history"
assert_bypass freebuff freebuff
assert_bypass kilo kilo --auto
assert_bypass devin devin --permission-mode dangerous --respect-workspace-trust false
assert_bypass amp amp --dangerously-allow-all
[[ ! -s $clipboard_log && ! -s $notification_history ]] || fail "Freebuff launcher leaves the clipboard alone without a prompt"
pass "agent launcher skips permission prompts for every supported agent"

printf '%s\n' "opencode" >"$agent_file"
reynard-agent
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == "--app-id=org.reynard.agent opencode --auto" ]] ||
  fail "agent launcher starts the selected agent without an initial prompt"
pass "agent launcher starts the selected agent without an initial prompt"

# A make icon on one of the agents panel's lines starts that line's agent on
# the task, not the default.
: >"$launch_log"
reynard-agent-make --agent claude theme
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == *"claude"*"Make me a new Reynard theme."* && ${launch_args[*]} != *opencode* ]] ||
  fail "make starts the named agent on the task: ${launch_args[*]}"
pass "make starts the named agent on the task"

reynard-agent-prompt --inline "Review this project"
mapfile -d '' -t inline_args <"$inline_log"
[[ ${inline_args[*]} == "opencode --auto --prompt Review this project" ]] ||
  fail "inline agent launcher runs in the current terminal"
pass "inline agent launcher runs in the current terminal"

# The prompt route exists so the router can tell a prompt from a subcommand, so
# cover the public routes and not only the binaries behind them.
: >"$launch_log"
reynard agent
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == "--app-id=org.reynard.agent opencode --auto" ]] ||
  fail "reynard agent routes to the launcher"

# With an agent chosen there is nothing to pick, so the keybinding launches.
: >"$launch_log"
: >"$menu_log"
reynard-agent --pick
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == "--app-id=org.reynard.agent opencode --auto" ]] ||
  fail "--pick launches once an agent is chosen"
[[ ! -s $menu_log ]] || fail "--pick opens no menu once an agent is chosen"
pass "--pick launches once an agent is chosen"

: >"$launch_log"
reynard agent prompt "Review this project"
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == "--app-id=org.reynard.agent opencode --auto --prompt Review this project" ]] ||
  fail "reynard agent prompt routes the prompt to the launcher"

: >"$launch_log"
if reynard agent Review this project >"$test_tmp/positional-output" 2>&1; then
  fail "reynard agent rejects a positional prompt"
fi
grep -F "reynard agent prompt" "$test_tmp/positional-output" >/dev/null ||
  fail "reynard agent points a positional prompt at the prompt route"
[[ ! -s $launch_log ]] || fail "reynard agent starts nothing for a positional prompt"
if reynard agent prompt '' >"$test_tmp/empty-prompt-output" 2>&1; then
  fail "reynard agent prompt rejects an empty prompt"
fi
[[ $(<"$test_tmp/empty-prompt-output") == "Usage: reynard agent prompt [--inline] <prompt...>" ]] ||
  fail "reynard agent prompt answers an empty prompt with its usage" "$(<"$test_tmp/empty-prompt-output")"
[[ ! -s $launch_log ]] || fail "reynard agent prompt starts nothing for an empty prompt"
pass "reynard agent keeps prompts on the prompt route"

printf '%s\n' "missing" >"$agent_file"
if REYNARD_TEST_MISSING_COMMAND=missing reynard-agent >"$test_tmp/missing-output" 2>&1; then
  fail "agent launcher rejects a missing default command"
fi
grep -F "missing is not installed" "$test_tmp/missing-output" >/dev/null ||
  fail "agent launcher explains when the default command is missing"
pass "agent launcher reports a missing default command"

# OpenClaw is its own self-updating runtime, managed through reynard-software.
cat >"$mock_bin/reynard-launch-openclaw" <<'SH'
#!/bin/bash
printf '%s\0' reynard-launch-openclaw "$@" >"$REYNARD_TEST_AGENT_INLINE_LOG"
SH
cat >"$mock_bin/openclaw" <<'SH'
#!/bin/bash
exit 0
SH
chmod +x "$mock_bin/reynard-launch-openclaw" "$mock_bin/openclaw"

: >"$launch_log"
: >"$terminal_log"
: >"$install_history"
REYNARD_TEST_OPENCLAW_INSTALLED=true reynard-default-agent openclaw
read -r chosen <"$agent_file"
[[ $chosen == openclaw ]] || fail "choosing OpenClaw records it as the default agent"
mapfile -d '' -t launch_args <"$launch_log"
[[ ${launch_args[*]} == "--app-id=org.reynard.agent reynard-launch-openclaw --tui" ]] ||
  fail "choosing OpenClaw launches its terminal UI"
[[ ! -s $terminal_log ]] || fail "an installed OpenClaw needs no install terminal"
pass "choosing OpenClaw uses its runtime and launches its terminal UI"

: >"$terminal_log"
REYNARD_TEST_OPENCLAW_INSTALLED=false reynard-default-agent openclaw
mapfile -d '' -t terminal_args <"$terminal_log"
[[ ${terminal_args[*]} == "reynard-default-agent --install openclaw" ]] ||
  fail "a missing OpenClaw routes through the install terminal"
pass "a missing OpenClaw routes through the install terminal"

: >"$stub_log"
: >"$inline_log"
REYNARD_TEST_OPENCLAW_INSTALLED=false reynard-default-agent --install openclaw >/dev/null
grep -Fx "software install openclaw" "$stub_log" >/dev/null ||
  fail "installing OpenClaw as default agent sets up its runtime"
mapfile -d '' -t inline_args <"$inline_log"
[[ ${inline_args[*]} == "reynard-launch-openclaw --tui" ]] ||
  fail "installing OpenClaw as default agent hands over to its terminal UI"
pass "installing OpenClaw as default agent sets up its runtime"

: >"$launch_log"
reynard agent prompt "Review this project"
mapfile -d '' -t launch_args <"$launch_log"
# Element-wise: the prompt must travel as one argv entry, which a space-joined
# comparison could not tell apart from a prompt split into words.
[[ ${#launch_args[@]} == 5 &&
  ${launch_args[0]} == "--app-id=org.reynard.agent" &&
  ${launch_args[1]} == "reynard-launch-openclaw" &&
  ${launch_args[2]} == "--tui" &&
  ${launch_args[3]} == "--message" &&
  ${launch_args[4]} == "Review this project" ]] ||
  fail "OpenClaw receives prompts through --message" "argv: ${launch_args[*]}"
pass "OpenClaw receives prompts through --message"

# Removing an agent's CLI leaves its sign-ins, but a default that's gone would
# leave the AI hotkey with nothing to open, so it asks for a new one.
applications="$HOME/.local/share/applications"
mkdir -p "$applications"
touch "$applications/reynard-agent-codex.desktop"
printf '%s\n' codex >"$agent_file"
"$ROOT/bin/reynard-software" remove codex >/dev/null
[[ ! -e $agent_file ]] || fail "removing the default agent's CLI clears the default"
[[ ! -e $applications/reynard-agent-codex.desktop ]] || fail "removing an agent's CLI removes its launcher"
printf '%s\n' claude >"$agent_file"
"$ROOT/bin/reynard-software" remove codex >/dev/null
[[ $(<"$agent_file") == "claude" ]] || fail "removing another agent's CLI keeps the default"
pass "removing an agent's CLI clears its launcher and a default it held"

# A sign-in whose CLI isn't installed here installs it in a terminal and then
# opens, rather than opening a window that fails.
: >"$launch_log"
: >"$terminal_log"
printf '%s\n' claude >"$agent_file"
REYNARD_TEST_MISSING_COMMAND=claude reynard-agent </dev/null >/dev/null 2>&1
[[ $(tr '\0' ' ' <"$terminal_log") == "reynard-software install claude && reynard-agent " ]] ||
  fail "launching a claude that isn't installed installs it first" "$(tr '\0' ' ' <"$terminal_log")"
[[ ! -s $launch_log ]] || fail "a claude that isn't installed opens no window before it is"
pass "launching an agent whose CLI isn't installed installs it, then opens it"

# Antigravity CLI's setup sets altScreenMode="always" without overwriting
# user choices and writes through a symlinked dotfiles settings file.
agy_bin="$test_tmp/agy-bin"
mkdir -p "$agy_bin" "$test_tmp/agy-fresh" "$test_tmp/agy-theirs/.gemini/antigravity-cli" \
  "$test_tmp/agy-linked/.gemini/antigravity-cli" "$test_tmp/agy-linked/dotfiles"
printf '#!/bin/bash\nexit 0\n' >"$agy_bin/agy"
printf '#!/bin/bash\nexit 0\n' >"$agy_bin/curl"
chmod +x "$agy_bin/agy" "$agy_bin/curl"
printf '{"trustedWorkspaces": ["/work"], "altScreenMode": "default"}\n' >"$test_tmp/agy-theirs/.gemini/antigravity-cli/settings.json"
printf '{"trustedWorkspaces": ["/work"]}\n' >"$test_tmp/agy-linked/dotfiles/agy-settings.json"
ln -s "$test_tmp/agy-linked/dotfiles/agy-settings.json" "$test_tmp/agy-linked/.gemini/antigravity-cli/settings.json"
for home in agy-fresh agy-theirs agy-linked; do
  HOME="$test_tmp/$home" REYNARD_PATH="$ROOT" PATH="$agy_bin:$ROOT/bin:/usr/bin:/bin" \
    "$ROOT/bin/reynard-agent-settings-agy" || fail "reynard-agent-settings-agy configures agy in $home"
done
[[ $(jq -c '.altScreenMode' "$test_tmp/agy-fresh/.gemini/antigravity-cli/settings.json") == '"always"' ]] ||
  fail "reynard-agent-settings-agy enables altScreenMode by default"
[[ $(jq -c '[.trustedWorkspaces, .altScreenMode]' "$test_tmp/agy-theirs/.gemini/antigravity-cli/settings.json") == '[["/work"],"default"]' ]] ||
  fail "reynard-agent-settings-agy keeps a user's own altScreenMode choice"
[[ -L $test_tmp/agy-linked/.gemini/antigravity-cli/settings.json && $(jq -c '[.trustedWorkspaces, .altScreenMode]' "$test_tmp/agy-linked/dotfiles/agy-settings.json") == '[["/work"],"always"]' ]] ||
  fail "reynard-agent-settings-agy merges defaults through a symlinked settings file"
pass "reynard-agent-settings-agy sets altScreenMode without overwriting user choices"

# Packaged Bun x64 agents require SSE4.2 + POPCNT (Nehalem). Pre-SSE4.2 CPUs
# fail cleanly before installing or launching, while Nehalem/Ivy Bridge,
# non-x86 hosts, non-Bun agents, and user-installed binaries outside /usr/bin
# continue working unchanged.
cpu_tmp="$test_tmp/cpu-check"
penryn="$cpu_tmp/cpuinfo-penryn"
ivybridge="$cpu_tmp/cpuinfo-ivybridge"
haswell="$cpu_tmp/cpuinfo-haswell"
x86_bin="$cpu_tmp/x86-bin"
arm_bin="$cpu_tmp/arm-bin"
cpu_mock="$cpu_tmp/mock-bin"
cpu_home="$cpu_tmp/home"
cpu_pkg_log="$cpu_tmp/pkg.log"
cpu_term_log="$cpu_tmp/term.log"
mkdir -p "$x86_bin" "$arm_bin" "$cpu_mock" "$cpu_home"

printf '#!/bin/bash\nexit 0\n' >"$x86_bin/reynard-hw-x86"
printf '#!/bin/bash\nexit 1\n' >"$arm_bin/reynard-hw-x86"
chmod +x "$x86_bin/reynard-hw-x86" "$arm_bin/reynard-hw-x86"

cat >"$penryn" <<'CPU'
processor	: 0
model name	: Intel(R) Core(TM)2 Duo CPU     L9400  @ 1.86GHz
flags		: fpu vme de pse tsc msr pae mce cx8 apic sep mtrr pge mca cmov pat pse36 clflush dts acpi mmx fxsr sse sse2 ss ht tm pbe syscall nx lm constant_tsc arch_perfmon pebs bts rep_good nopl cpuid aperfmperf pni dtes64 monitor ds_cpl vmx smx est tm2 ssse3 cx16 xtpr pdcm sse4_1 xsave lahf_lm pti tpr_shadow vnmi flexpriority vpid dtherm ida
CPU

cat >"$ivybridge" <<'CPU'
processor	: 0
model name	: Intel(R) Core(TM) i5-3210M CPU @ 2.50GHz
flags		: fpu vme de pse tsc msr pae mce cx8 apic sep mtrr pge mca cmov pat pse36 clflush dts acpi mmx fxsr sse sse2 ss ht tm pbe syscall nx rdtscp lm constant_tsc arch_perfmon pebs bts rep_good nopl xtopology nonstop_tsc cpuid pni pclmulqdq dtes64 monitor ds_cpl vmx est tm2 ssse3 cx16 xtpr pdcm pcid sse4_1 sse4_2 x2apic popcnt tsc_deadline_timer aes xsave avx f16c rdrand lahf_lm
CPU

cat >"$haswell" <<'CPU'
processor	: 0
model name	: Intel(R) Core(TM) i7-4770 CPU @ 3.40GHz
flags		: fpu vme de pse tsc msr pae mce cx8 apic sep mtrr pge mca cmov pat pse36 clflush dts acpi mmx fxsr sse sse2 ss ht tm pbe syscall nx pdpe1gb rdtscp lm constant_tsc avx f16c rdrand sse4_1 sse4_2 popcnt avx2 bmi1 bmi2
CPU

bun_agents=(pi claude opencode omp kilo freebuff amp ori)

for agent in "${bun_agents[@]}"; do
  err=$(PATH="$x86_bin:$ROOT/bin:/usr/bin:/bin" REYNARD_CPUINFO_PATH="$penryn" "$ROOT/bin/reynard-agent-cpu-supported" "$agent" 2>&1) &&
    fail "Penryn must reject $agent"
  [[ $err == *"SSE4.2 and POPCNT"* ]] || fail "Penryn error for $agent should mention SSE4.2 and POPCNT" "$err"
done
for agent in codex copilot openclaw; do
  PATH="$x86_bin:$ROOT/bin:/usr/bin:/bin" REYNARD_CPUINFO_PATH="$penryn" "$ROOT/bin/reynard-agent-cpu-supported" "$agent" ||
    fail "Penryn must allow non-Bun agent $agent"
done
pass "Penryn (SSE4.1 only) rejects packaged Bun agents and allows non-Bun agents"

for agent in "${bun_agents[@]}"; do
  PATH="$x86_bin:$ROOT/bin:/usr/bin:/bin" REYNARD_CPUINFO_PATH="$ivybridge" "$ROOT/bin/reynard-agent-cpu-supported" "$agent" ||
    fail "Ivy Bridge (SSE4.2 + POPCNT) must allow $agent"
  PATH="$x86_bin:$ROOT/bin:/usr/bin:/bin" REYNARD_CPUINFO_PATH="$haswell" "$ROOT/bin/reynard-agent-cpu-supported" "$agent" ||
    fail "Haswell+ must allow $agent"
  PATH="$arm_bin:$ROOT/bin:/usr/bin:/bin" REYNARD_CPUINFO_PATH="$penryn" "$ROOT/bin/reynard-agent-cpu-supported" "$agent" ||
    fail "non-x86 host must allow $agent"
done
pass "Ivy Bridge, Haswell+, and non-x86 hosts allow all packaged Bun agents"

printf '#!/bin/bash\necho "$@" >>"%s"\n' "$cpu_term_log" >"$cpu_mock/reynard-launch-floating-terminal-with-presentation"
printf '#!/bin/bash\nexit 0\n' >"$cpu_mock/reynard-agent-launcher"
printf '#!/bin/bash\nexit 0\n' >"$cpu_mock/reynard-agent-account-dispatch"
printf '#!/bin/bash\nexit 0\n' >"$cpu_mock/reynard-agent-instructions"
chmod +x "$cpu_mock"/*

run_penryn() {
  HOME="$cpu_home" REYNARD_PATH="$ROOT" REYNARD_CPUINFO_PATH="$penryn" \
    PATH="$x86_bin:$cpu_mock:$ROOT/bin:/usr/bin:/bin" "$@"
}

err=$(run_penryn "$ROOT/bin/reynard-software" install claude 2>&1) &&
  fail "installing claude must fail on Penryn"
[[ $err == *"SSE4.2 and POPCNT"* ]] || fail "installing claude on Penryn error mismatch" "$err"
[[ ! -s $cpu_pkg_log ]] || fail "claude must not install on unsupported CPU"

err=$(run_penryn "$ROOT/bin/reynard-default-agent" --select claude 2>&1) &&
  fail "reynard-default-agent --select claude must fail on Penryn"
[[ $err == *"SSE4.2 and POPCNT"* ]] || fail "reynard-default-agent --select claude error mismatch" "$err"
[[ ! -s $cpu_term_log ]] || fail "reynard-default-agent must not open floating terminal on unsupported CPU"

err=$(run_penryn "$ROOT/bin/reynard-agent" --agent opencode 2>&1) &&
  fail "reynard-agent --agent opencode must fail on Penryn"
[[ $err == *"SSE4.2 and POPCNT"* ]] || fail "reynard-agent --agent opencode error mismatch" "$err"
[[ ! -s $cpu_term_log ]] || fail "reynard-agent must not open floating terminal on unsupported CPU"
pass "reynard-software, default-agent, and agent fail cleanly on Penryn without installing"

cpu_user_bin="$cpu_home/.local/bin"
mkdir -p "$cpu_user_bin"
printf '#!/bin/bash\nexit 0\n' >"$cpu_user_bin/claude"
printf '#!/bin/bash\nexit 0\n' >"$cpu_user_bin/pi"
chmod +x "$cpu_user_bin/claude" "$cpu_user_bin/pi"

run_penryn_user() {
  HOME="$cpu_home" REYNARD_PATH="$ROOT" REYNARD_CPUINFO_PATH="$penryn" \
    PATH="$cpu_user_bin:$x86_bin:$cpu_mock:$ROOT/bin:/usr/bin:/bin" "$@"
}

run_penryn_user "$ROOT/bin/reynard-software" detect claude ||
  fail "user-installed claude in ~/.local/bin must pass detect on Penryn"
run_penryn_user "$ROOT/bin/reynard-default-agent" --installed pi ||
  fail "user-installed pi in ~/.local/bin must pass --installed on Penryn"
run_penryn_user "$ROOT/bin/reynard-default-agent" --select claude ||
  fail "user-installed claude in ~/.local/bin must pass --select on Penryn"
run_penryn_user "$ROOT/bin/reynard-default-agent" --select pi ||
  fail "user-installed pi in ~/.local/bin must pass --select on Penryn"
run_penryn_user "$ROOT/bin/reynard-agent" --check --agent claude ||
  fail "user-installed claude in ~/.local/bin must pass reynard-agent --check on Penryn"
pass "user-installed binaries outside /usr/bin are allowed on pre-SSE4.2 CPUs"

# Pi is a base package, so selection cannot install it when it is missing.
ln -s "$(command -v awk)" "$cpu_mock/awk"
ln -s "$(command -v grep)" "$cpu_mock/grep"
err=$(HOME="$cpu_home" REYNARD_PATH="$ROOT" REYNARD_CPUINFO_PATH="$ivybridge" \
  PATH="$x86_bin:$cpu_mock:$ROOT/bin" "$ROOT/bin/reynard-default-agent" pi 2>&1) &&
  fail "selecting missing Pi should fail without installing"
[[ $err == "Pi is not installed" && ! -s $cpu_term_log ]] ||
  fail "selecting missing Pi should explain why without opening a terminal" "$err"
pass "missing Pi never opens an installation terminal"

# Missing mise and a failed mise install must explain themselves instead of
# leaving the user with a bare "unavailable" or a raw mise trace.
cli_fail_bin="$test_tmp/cli-fail-bin"
mkdir -p "$cli_fail_bin"
ln -s "$(type -P bash)" "$cli_fail_bin/bash"
for command in forage jq grep; do
  ln -s "$(type -P "$command")" "$cli_fail_bin/$command"
done
printf '#!/bin/bash\nexit 0\n' >"$cli_fail_bin/reynard-agent-cpu-supported"
chmod +x "$cli_fail_bin/reynard-agent-cpu-supported"

err=$(HOME="$cpu_home" PATH="$cli_fail_bin" "$ROOT/bin/reynard-software" install claude 2>&1) &&
  fail "claude install must fail when mise is missing"
[[ $err == *"mise is required"* && $err == *"mise.jdx.dev"* ]] ||
  fail "a missing mise must explain how to get it" "$err"
pass "a missing mise explains how to install the AI CLI"

printf '#!/bin/bash\nexit 1\n' >"$cli_fail_bin/mise"
chmod +x "$cli_fail_bin/mise"
err=$(HOME="$cpu_home" PATH="$cli_fail_bin:$ROOT/bin:/usr/bin:/bin" "$ROOT/bin/reynard-software" install codex 2>&1) &&
  fail "codex install must fail when mise use fails"
[[ $err == *"Could not install Codex"* && $err == *"Check your network"* ]] ||
  fail "a failed mise install must say what to check next" "$err"
pass "a failed mise install says what to check next"

printf '#!/bin/bash\nexit 0\n' >"$cli_fail_bin/mise"
printf '#!/bin/bash\nexit 1\n' >"$cli_fail_bin/reynard-agent-account-dispatch"
chmod +x "$cli_fail_bin/mise" "$cli_fail_bin/reynard-agent-account-dispatch"
err=$(HOME="$cpu_home" PATH="$cli_fail_bin:$ROOT/bin:/usr/bin:/bin" "$ROOT/bin/reynard-software" install codex 2>&1) ||
  fail "a failed account integration must not fail the install"
[[ $err == *"account switching could not be set up"* ]] ||
  fail "a failed account integration must be visible" "$err"
pass "a failed account integration warns without failing the install"
# reynard-agent-instructions refuses unknown harness names (including the
# internal ~/.config/AGENTS.md target name and empty strings) without creating
# links or opening the editor, while accepting every known harness, including
# those that need no link of their own.
instructions_home="$test_tmp/instructions-home"
mkdir -p "$instructions_home"
editor_log="$test_tmp/instructions-editor"
printf '#!/bin/bash\nprintf "%%s\\n" "$*" >>"%s"\n' "$editor_log" >"$mock_bin/reynard-launch-editor"
chmod +x "$mock_bin/reynard-launch-editor"

for bad in unknownharness config ""; do
  if HOME="$instructions_home" reynard-agent-instructions "$bad" >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err"; then
    fail "reynard-agent-instructions refuses unknown harness '$bad'"
  fi
  grep -Fq "Unknown harness: $bad" "$test_tmp/instructions.err" ||
    fail "reynard-agent-instructions names rejected harness '$bad'" "$(<"$test_tmp/instructions.err")"
done

: >"$editor_log"
if HOME="$instructions_home" reynard-agent-instructions --edit codex unknownharness >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err"; then
  fail "reynard-agent-instructions refuses mixed valid and unknown harnesses"
fi
grep -Fq "Unknown harness: unknownharness" "$test_tmp/instructions.err" ||
  fail "reynard-agent-instructions names unknown harness in mixed args" "$(<"$test_tmp/instructions.err")"
[[ ! -e $instructions_home/.agents/AGENTS.md && ! -e $instructions_home/.codex/AGENTS.md && ! -s $editor_log ]] ||
  fail "reynard-agent-instructions creates nothing and opens no editor when any harness is unknown"

for noop in omp kimi dsh devin muse openclaw hermes cursor-agent ori local; do
  HOME="$instructions_home" reynard-agent-instructions "$noop" >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err" ||
    fail "reynard-agent-instructions accepts no-link harness $noop" "$(<"$test_tmp/instructions.err")"
  [[ ! -s $test_tmp/instructions.err ]] ||
    fail "reynard-agent-instructions is silent on stderr for no-link harness $noop" "$(<"$test_tmp/instructions.err")"
done

HOME="$instructions_home" reynard-agent-instructions codex crush >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err" ||
  fail "reynard-agent-instructions links valid harnesses" "$(<"$test_tmp/instructions.err")"
[[ -L $instructions_home/.codex/AGENTS.md && -L $instructions_home/.config/AGENTS.md && ! -s $test_tmp/instructions.err ]] ||
  fail "reynard-agent-instructions links codex and shared config harnesses"

rm -f "$instructions_home/.config/AGENTS.md"
HOME="$instructions_home" reynard-agent-instructions >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err" ||
  fail "reynard-agent-instructions unnamed run succeeds" "$(<"$test_tmp/instructions.err")"
[[ -L $instructions_home/.config/AGENTS.md && ! -s $test_tmp/instructions.err ]] ||
  fail "reynard-agent-instructions unnamed run still links ~/.config/AGENTS.md"

instructions_existing_home="$test_tmp/instructions-existing-home"
mkdir -p "$instructions_existing_home/.codex" "$instructions_existing_home/.config"
printf '%s\n' 'Existing Codex instructions' >"$instructions_existing_home/.codex/AGENTS.md"
printf '%s\n' 'Existing shared config instructions' >"$instructions_existing_home/.config/AGENTS.md"
HOME="$instructions_existing_home" reynard-agent-instructions >"$test_tmp/instructions.out" 2>"$test_tmp/instructions.err" ||
  fail "reynard-agent-instructions links existing instructions" "$(<"$test_tmp/instructions.err")"
[[ $(<"$instructions_existing_home/.agents/AGENTS.md") == 'Existing Codex instructions' && $(<"$instructions_existing_home/.config/AGENTS.md.bak") == 'Existing shared config instructions' ]] ||
  fail "reynard-agent-instructions preserves which file supplies existing shared instructions"

rm "$mock_bin/reynard-launch-editor"
pass "reynard-agent-instructions refuses unknown harnesses and accepts every known one"

# The desktop apps: Claude and ChatGPT open the account asked for beside the one
# in use, and Antigravity, with its one sign-in, starts again on it.
apps="$test_tmp/apps"
opened="$apps/opened" switched="$apps/switched"
mkdir -p "$apps/bin" "$apps/home" "$apps/data/applications" "$apps/state/reynard/agents/accounts"
touch "$apps/data/applications/"{com.anthropic.ClaudeDesktop,com.openai.ChatGPT,com.google.Antigravity}.desktop
registry="$apps/state/reynard/agents/accounts"
for provider in claude codex agy; do
  jq -n --arg home "$registry/$provider/work" '{active: "work", seated: "work", accounts: [
    {id: "main", label: "Main", home: "", primary: true, email: "main@example.com"},
    {id: "work", label: "Work\nTeam", home: $home, primary: false, email: "work@example.com"}]}' >"$registry/$provider.json"
done
cat >"$apps/bin/uwsm-app" <<SH
#!/bin/bash
[[ \$1 == "--" ]] && shift
printf '%s ' "\$@" >"$opened"
SH
printf '#!/bin/bash\necho "$*" >"%s"\n' "$switched" >"$apps/bin/reynard-agent-account-use"
printf '#!/bin/bash\necho "install $*" >>"%s"\nexit 1\n' "$opened" >"$apps/bin/reynard-software-progress"
printf '#!/bin/bash\nif [[ $1 == "clients" ]]; then echo "${WINDOWS:-[]}"; else echo "focus $*" >>"%s"; fi\n' "$opened" >"$apps/bin/hyprctl"
chmod +x "$apps/bin/"*
desktop() {
  : >"$opened"
  : >"$switched"
  env -u CLAUDE_CONFIG_DIR PATH="$apps/bin:$PATH" HOME="$apps/home" XDG_STATE_HOME="$apps/state" XDG_DATA_HOME="$apps/data" XDG_DATA_DIRS="$apps/data" \
    REYNARD_PROC_PATH="$apps/proc" REYNARD_PATH="$ROOT" reynard-agent-desktop "$@"
}
# The apps' processes, as Linux tells of them. Electron can join a command line
# into one string.
running() {
  mkdir -p "$apps/proc/$1"
  echo "0::/user.slice/app.slice/app-flatpak-$2-12345.scope" >"$apps/proc/$1/cgroup"
  printf '%s\0' "$3" >"$apps/proc/$1/cmdline"
}
sleep 60 &
antigravity_pid=$!
trap 'kill "$antigravity_pid" 2>/dev/null || true; rm -rf "$test_tmp"' EXIT
running 1 com.anthropic.ClaudeDesktop "claude-desktop --ozone-platform-hint=auto"
running 2 com.anthropic.ClaudeDesktop "claude-desktop --user-data-dir=$registry/claude/.desktop/work claude://code/new"
running 3 org.example.Other "claude-desktop"
running "$antigravity_pid" com.google.Antigravity antigravity-app
main_window='{"class":"com.anthropic.Claude","address":"0xmain","pid":1}'
work_window='{"class":"com.anthropic.Claude","address":"0xwork","pid":2}'
other_window='{"class":"com.anthropic.ClaudeDesktop","address":"0xother","pid":3}'

WINDOWS="[$main_window]" desktop claude
[[ $(<"$opened") == *" flatpak run com.anthropic.ClaudeDesktop --user-data-dir=$registry/claude/.desktop/work " ]] ||
  fail "an added account opens in a profile of its own, beside the main one's window" "$(<"$opened")"
WINDOWS="[$other_window,$work_window]" desktop claude --account main
[[ $(<"$opened") == *" flatpak run com.anthropic.ClaudeDesktop " && ! -s $switched ]] || fail "the main account opens beside another's window, without a switch" "$(<"$opened")"
WINDOWS="[$other_window,$main_window,$work_window]" desktop claude --account work
[[ $(<"$opened") == "focus "*0xwork* && $(<"$opened") != *flatpak* ]] || fail "an account's open window comes forward" "$(<"$opened")"
desktop claude --prompt "Fix a & b" --dir "$apps"
[[ $(<"$opened") == *" claude://code/new?prompt=Fix%20a%20%26%20b&folder=%2F"* ]] || fail "a prompt opens as a new session in its folder" "$(<"$opened")"
if desktop claude --account nobody 2>/dev/null || [[ -s $opened ]]; then fail "an account that isn't there opens nothing" "$(<"$opened")"; fi

desktop codex
[[ $(<"$opened") == *" CODEX_HOME=$registry/codex/work "* ]] || fail "ChatGPT gets the account's Codex home" "$(<"$opened")"
CODEX_HOME=/elsewhere desktop codex --account main
[[ $(<"$opened") == "env -u CODEX_HOME "* ]] || fail "ChatGPT's main account keeps to Codex's own home" "$(<"$opened")"

antigravity="{\"class\":\"Antigravity\",\"address\":\"0xagy\",\"pid\":$antigravity_pid}"
WINDOWS="[$antigravity]" desktop agy --account main
[[ $(<"$switched") == "agy main" && $(<"$opened") == *" flatpak run com.google.Antigravity "* ]] && ! kill -0 "$antigravity_pid" 2>/dev/null ||
  fail "Antigravity on another account starts again on the one asked for" "$(<"$opened")"

if desktop opencode 2>/dev/null; then fail "an app that did not install does not open"; fi
[[ $(<"$opened") == "install --foreground --quiet install opencode-desktop" ]] || fail "a missing app is installed first" "$(<"$opened")"
status=0
desktop pi 2>/dev/null || status=$?
(( status == 3 )) || fail "an agent without a desktop app says so"
pass "desktop apps open on the account asked for"

# The panel's button shows for the Flatpaks the catalog installs.
sed -n '/desktopApps: ({/,/})/p' "$ROOT/shell/plugins/agents/Panel.qml" | sed -n 's/^ *\([a-z]*\): "\(.*\..*\)",\?$/\1 \2/p' >"$apps/panel"
(( $(wc -l <"$apps/panel") > 4 )) || fail "the panel's desktop apps can be read"
while read -r agent id; do
  entry=$(reynard-agent-app-id --software "$agent")
  [[ $(jq -r --arg id "$entry" '.[] | select(.id == $id) | .ref' "$ROOT/default/reynard/software.json") == "$id" ]] || fail "the panel knows $agent's desktop app by the id it installs as" "$id"
done <"$apps/panel"
pass "the panel knows each desktop app by the id it installs as"
