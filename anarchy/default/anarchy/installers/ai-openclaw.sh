#!/bin/bash
set -euo pipefail

unit_dir="$HOME/.config/systemd/user"

unit_stopped() {
  local state
  state=$(systemctl --user is-active "$1" 2>/dev/null) || true
  [[ $state == inactive || $state == failed ]]
}

case "${1:-}" in
detect)
  type -P openclaw >/dev/null 2>&1 || [[ -x $HOME/.openclaw/bin/openclaw ]]
  ;;
install)
  type -P mise >/dev/null 2>&1 || { echo "mise is unavailable" >&2; exit 3; }
  echo "Installing OpenClaw..."
  mise use --global npm:openclaw@latest

  icon=""
  if prefix=$(mise where npm:openclaw 2>/dev/null); then
    candidate="$prefix/lib/node_modules/openclaw/dist/control-ui/apple-touch-icon.png"
    [[ -r $candidate ]] && icon=$candidate
  fi
  echo "Installing the OpenClaw web app..."
  anarchy-webapp-install OpenClaw "http://127.0.0.1:18789" \
    "$icon" \
    anarchy-launch-openclaw

  if [[ -f $HOME/.openclaw/openclaw.json ]]; then
    echo "Opening OpenClaw..."
    setsid uwsm-app -- gtk-launch OpenClaw >/dev/null 2>&1 &
  elif [[ -t 0 ]] && anarchy-openclaw-onboard && [[ -f $HOME/.openclaw/openclaw.json ]]; then
    echo "Opening OpenClaw..."
    setsid uwsm-app -- gtk-launch OpenClaw >/dev/null 2>&1 &
  fi

  echo ""
  echo "OpenClaw has been installed."
  echo "If you skipped onboarding, launching OpenClaw from the app grid resumes it."
  ;;
update)
  type -P mise >/dev/null 2>&1 || exit 3
  mise upgrade npm:openclaw
  ;;
remove)
  for unit_file in "$unit_dir"/openclaw-gateway.service "$unit_dir"/openclaw-node.service; do
    [[ -f $unit_file ]] || continue
    unit=${unit_file##*/}
    role=${unit#openclaw-}
    role=${role%.service}
    if openclaw "$role" uninstall >/dev/null 2>&1 ||
      systemctl --user disable --now "$unit" 2>/dev/null ||
      unit_stopped "$unit"; then
      rm -f "$unit_file" "$unit_file.bak" "$unit_file".reconcile-*.bak "$unit_dir/default.target.wants/$unit"
      systemctl --user daemon-reload 2>/dev/null || true
      systemctl --user reset-failed "$unit" 2>/dev/null || true
      rm -f "$HOME/.local/state/anarchy/openclaw-stopped/$role"
    else
      echo "Could not stop $unit; OpenClaw was not removed." >&2
      exit 1
    fi
  done

  echo "Removing OpenClaw..."
  if type -P mise >/dev/null 2>&1; then
    mise uninstall npm:openclaw --all
    mise rm -g npm:openclaw >/dev/null 2>&1 || true
  fi

  if [[ -L $HOME/.local/bin/openclaw && $(readlink -- "$HOME/.local/bin/openclaw") == "$HOME/.openclaw/bin/openclaw" ]]; then
    rm -f "$HOME/.local/bin/openclaw"
  fi
  rm -rf "$HOME/.local/state/anarchy/openclaw-stopped"
  rm -f "$HOME/.local/share/applications/OpenClaw.desktop"
  rm -f "$HOME/.local/share/icons/hicolor/256x256/apps/openclaw.png"
  gtk-update-icon-cache "$HOME/.local/share/icons/hicolor" &>/dev/null || true

  state_removed=false
  if [[ -d $HOME/.openclaw && -t 0 ]]; then
    size=$(du -sh "$HOME/.openclaw" 2>/dev/null | cut -f1)
    if [[ $size =~ ^([0-9]+([.,][0-9]+)?)([A-Za-z]*)$ ]] && number=$(anarchy-i18n --number "${BASH_REMATCH[1]/,/.}"); then
      size="$number${BASH_REMATCH[3]}"
    fi
    if gum confirm --default=false --affirmative "$(anarchy-i18n common.yes)" --negative "$(anarchy-i18n common.no)" "$(anarchy-i18n openclaw.deleteData "$size")"; then
      rm -rf "$HOME/.openclaw" "$HOME/.openclaw.update-captures"
      state_removed=true
    fi
  fi

  echo ""
  echo "OpenClaw has been removed."
  if [[ $state_removed == true ]]; then
    echo "Its chats, memories, and settings in ~/.openclaw are gone too."
  elif [[ -d $HOME/.openclaw ]]; then
    echo "Your agent's chats, memories, and settings are still in ~/.openclaw."
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
