#!/bin/bash
set -euo pipefail

agent=${1:-}
op=${2:-}
[[ -n $agent && -n $op ]] || {
  echo "Usage: $0 <agent> <detect|install|update|remove>" >&2
  exit 1
}

needs_cpu_check=false
method=""
target=""
bin="$agent"
alt_screen_agy=false

case "$agent" in
claude) method=mise; target="npm:@anthropic-ai/claude-code"; needs_cpu_check=true ;;
codex) method=mise; target="npm:@openai/codex"; needs_cpu_check=true ;;
opencode) method=mise; target="npm:opencode-ai"; needs_cpu_check=true ;;
amp) method=curl; target="https://ampcode.com/install.sh"; needs_cpu_check=true ;;
agy) method=curl; target="https://antigravity.google/cli/install.sh"; alt_screen_agy=true ;;
copilot) method=mise; target="npm:@github/copilot" ;;
crush) method=brew; target="charmbracelet/tap/crush" ;;
cursor-agent) method=curl; target="https://cursor.com/install"; needs_cpu_check=true ;;
dsh) method=mise; target="npm:@deepseek-ai/dsh" ;;
devin) method=curl; target="https://cli.devin.ai/install.sh" ;;
freebuff) method=mise; target="npm:freebuff" ;;
grok) method=mise; target="npm:@vibe-kit/grok-cli" ;;
kilo) method=mise; target="npm:@kilocode/cli" ;;
kimi) method=curl; target="https://code.kimi.com/kimi-code/install.sh" ;;
mcode) method=mise; target="npm:@minimax-ai/code" ;;
muse) method=curl; target="https://dev.meta.ai/install.sh" ;;
omp) method=mise; target="npm:@oh-my-pi/pi-coding-agent" ;;
ori) method=curl; target="https://openrouter.ai/labs/ori/install.sh" ;;
qwen) method=mise; target="npm:@qwen-code/qwen-code" ;;
*)
  echo "Unknown AI CLI agent: $agent" >&2
  exit 1
  ;;
esac

require_mise() {
  type -P mise >/dev/null 2>&1 || {
    echo "mise is required to install $agent but is not on PATH. It ships in the Anarchy base image; reinstall the image or install mise from https://mise.jdx.dev first." >&2
    return 3
  }
}

require_brew() {
  if type -P brew >/dev/null 2>&1; then
    return 0
  fi
  if [[ -t 0 ]] && type -P brew-install >/dev/null 2>&1; then
    brew-install || return 1
    type -P brew >/dev/null 2>&1 && return 0
  fi
  echo "Homebrew is unavailable (run 'brew-install' first)" >&2
  return 3
}

run_curl_installer() {
  local installer
  installer=$(mktemp)
  trap 'rm -f "$installer"' RETURN
  curl -fsSL --retry 3 "$target" -o "$installer"
  sh "$installer"
}

merge_agy_settings() {
  local settings_dir="$HOME/.gemini/antigravity-cli"
  local settings="$settings_dir/settings.json"
  local target_file defaults='{"altScreenMode": "always"}'
  mkdir -p "$settings_dir"
  if [[ ! -e $settings && ! -L $settings ]]; then
    jq -n "$defaults" >"$settings"
  elif jq -e --argjson defaults "$defaults" 'type == "object" and ($defaults | keys) - keys != []' "$settings" &>/dev/null; then
    target_file=$(realpath "$settings")
    local tmp
    tmp=$(mktemp "$target_file.XXXXXX")
    jq --argjson defaults "$defaults" '$defaults + .' "$target_file" >"$tmp" && mv "$tmp" "$target_file"
  fi
}

detect_cli() {
  local location
  location=$(type -aP "$bin" | grep -vFm1 /anarchy/agent-accounts/bin/ || true)
  [[ -n $location ]] || return 1
  if [[ $needs_cpu_check == "true" && ( $location == "/usr/bin/$bin" || $location == "/bin/$bin" ) ]]; then
    anarchy-agent-cpu-supported "$agent" >/dev/null 2>&1 || return 1
  fi
  return 0
}

post_install() {
  [[ $alt_screen_agy == "true" ]] && merge_agy_settings
  if type -P anarchy-agent-integrate-herdr >/dev/null 2>&1; then
    anarchy-agent-integrate-herdr "$agent" || echo "warning: Herdr integration failed for $agent" >&2
  fi
  if type -P anarchy-agent-account-dispatch >/dev/null 2>&1; then
    anarchy-agent-account-dispatch "$agent" ||
      echo "warning: account switching could not be set up for $agent; run 'anarchy-agent-account-dispatch $agent' to retry" >&2
  fi
}

case "$op" in
detect)
  detect_cli
  ;;
install)
  if [[ $needs_cpu_check == "true" ]] && ! anarchy-agent-cpu-supported "$agent"; then
    exit 1
  fi
  case "$method" in
  mise)
    require_mise || exit $?
    if ! mise use --global "$target"; then
      echo "Could not install $agent from $target with mise. Check your network and npm registry, then try 'anarchy software install $agent' again." >&2
      exit 1
    fi
    ;;
  brew)
    require_brew || exit $?
    brew install "$target"
    ;;
  curl)
    run_curl_installer
    ;;
  esac
  post_install
  ;;
update)
  if [[ $needs_cpu_check == "true" ]] && ! anarchy-agent-cpu-supported "$agent"; then
    exit 1
  fi
  case "$method" in
  mise)
    require_mise || exit $?
    if ! mise upgrade "$target"; then
      echo "Could not update $agent from $target with mise. Check your network and try again." >&2
      exit 1
    fi
    ;;
  brew)
    require_brew || exit $?
    brew upgrade "$target"
    ;;
  curl)
    run_curl_installer
    post_install
    ;;
  esac
  ;;
remove)
  case "$method" in
  mise)
    if type -P mise >/dev/null 2>&1; then
      mise uninstall "$target" --all || true
      mise rm -g "$target" >/dev/null 2>&1 || true
    fi
    ;;
  brew)
    if type -P brew >/dev/null 2>&1; then
      brew uninstall "$target" || true
    fi
    ;;
  curl)
    location=$(type -aP "$bin" | grep -vFm1 /anarchy/agent-accounts/bin/ || true)
    if [[ -n $location && ( $location == "$HOME/.local/bin/"* || $location == "$HOME/.amp/"* || $location == "$HOME/.cursor/"* ) ]]; then
      rm -f "$location"
    fi
    ;;
  esac
  rm -f "$HOME/.local/share/applications/anarchy-agent-$agent.desktop"
  type -P anarchy-agent-account-dispatch >/dev/null 2>&1 && anarchy-agent-account-dispatch "$agent" || true
  agent_file="$HOME/.config/anarchy/defaults/agent"
  if [[ -f $agent_file ]] && grep -qx "$agent" "$agent_file"; then
    rm -f "$agent_file"
  fi
  ;;
*)
  echo "Usage: $0 <agent> <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
