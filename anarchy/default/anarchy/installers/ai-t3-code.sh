#!/bin/bash
set -euo pipefail

T3CODE_HOME="${T3CODE_HOME:-$HOME/.t3}"
T3CODE_STATE_DIR="$T3CODE_HOME/userdata"
T3CODE_APPIMAGE="$HOME/.local/share/t3code/T3-Code.AppImage"
REPO_URL="https://github.com/pingdotgg/t3code"
APP_DIR="$HOME/.local/share/t3code"
DESKTOP_FILE="$HOME/.local/share/applications/t3code.desktop"
ICON_DIR="$HOME/.local/share/icons/hicolor"

t3_cli() {
  local mount="" status=0
  t3_cli_work=$(mktemp -d)
  : >"$t3_cli_work/mount"
  "$T3CODE_APPIMAGE" --appimage-mount >"$t3_cli_work/mount" 2>/dev/null &
  t3_cli_mounter=$!
  trap 'kill "$t3_cli_mounter" 2>/dev/null || true; rm -rf "$t3_cli_work"' EXIT
  trap 'exit 130' INT TERM
  while kill -0 "$t3_cli_mounter" 2>/dev/null; do
    mount=$(head -n 1 "$t3_cli_work/mount")
    [[ -d $mount ]] && break
    mount=""
    sleep 0.05
  done
  if [[ -n $mount ]]; then
    ELECTRON_RUN_AS_NODE=1 "$mount/t3code" "$mount/resources/app.asar/apps/server/dist/bin.mjs" "$@" || status=$?
  else
    echo "Could not open $T3CODE_APPIMAGE." >&2
    status=1
  fi
  kill "$t3_cli_mounter" 2>/dev/null || true
  wait "$t3_cli_mounter" 2>/dev/null || true
  rm -rf "$t3_cli_work"
  trap - EXIT INT TERM
  return "$status"
}

install_appimage() {
  local channel=$1
  local exec_unsafe='["`$\\|&]'
  if [[ $T3CODE_APPIMAGE =~ $exec_unsafe ]]; then
    echo "T3 Code cannot be installed under $HOME: the path has characters a launcher cannot run." >&2
    return 1
  fi

  local work download feed_url tag version file sha512 name exec_path launcher link link_target
  work=$(mktemp -d)
  download="$APP_DIR/.T3-Code.AppImage.download"
  trap 'rm -rf "$work" "$download"' RETURN

  if [[ $channel == "stable" ]]; then
    feed_url="$REPO_URL/releases/latest/download/latest-linux.yml"
  else
    tag=$(curl -fsSL --retry 3 "https://api.github.com/repos/pingdotgg/t3code/releases?per_page=100" |
      jq -r '[.[] | select(.draft | not) | .tag_name | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+-nightly\\.[0-9]+\\.[0-9]+$"))][0] // empty')
    if [[ -z $tag ]]; then
      echo "Could not find a T3 Code nightly release." >&2
      return 1
    fi
    feed_url="$REPO_URL/releases/download/$tag/nightly-linux.yml"
  fi

  curl -fsSL --retry 3 --retry-all-errors "$feed_url" -o "$work/feed.yml"
  version=$(sed -n 's/^version: *//p' "$work/feed.yml")
  file=$(sed -n 's/^path: *//p' "$work/feed.yml")
  sha512=$(sed -n 's/^sha512: *//p' "$work/feed.yml")
  if [[ -z $version || -z $sha512 || ! $file =~ ^T3-Code-[A-Za-z0-9._-]+\.AppImage$ ]]; then
    echo "T3 Code's release feed at $feed_url is not in the expected format." >&2
    return 1
  fi

  echo "Downloading T3 Code $version..."
  mkdir -p "$APP_DIR"
  curl -fL --retry 3 --retry-all-errors --progress-bar "$REPO_URL/releases/download/v$version/$file" -o "$download"
  if [[ $(openssl dgst -sha512 -binary "$download" | base64 -w0) != "$sha512" ]]; then
    echo "The T3 Code download does not match its release checksum." >&2
    return 1
  fi
  chmod 755 "$download"

  (
    cd "$work"
    "$download" --appimage-extract t3code.desktop >/dev/null
    "$download" --appimage-extract 'usr/share/icons/hicolor/*/apps/t3code.png' >/dev/null
  )
  for icon in "$work"/squashfs-root/usr/share/icons/hicolor/*/apps/t3code.png; do
    size=${icon#"$work/squashfs-root/usr/share/icons/hicolor/"}
    install -Dm644 "$icon" "$ICON_DIR/${size%%/*}/apps/t3code.png"
  done
  gtk-update-icon-cache "$ICON_DIR" &>/dev/null || true

  if [[ $channel == "nightly" ]]; then
    name="T3 Code (Nightly)"
  else
    name="T3 Code"
  fi
  exec_path=${T3CODE_APPIMAGE//%/%%}
  mkdir -p "$(dirname "$DESKTOP_FILE")"
  sed -e "s|^Exec=.*|Exec=\"$exec_path\" %U\nTryExec=$T3CODE_APPIMAGE|" -e "s|^Name=.*|Name=$name|" \
    -e '/^X-AppImage-Version=/d' "$work/squashfs-root/t3code.desktop" >"$work/t3code.desktop"
  install -Dm755 "$work/t3code.desktop" "$DESKTOP_FILE"
  update-desktop-database "$HOME/.local/share/applications"

  launcher="$T3CODE_HOME/bin/t3"
  link="$HOME/.local/bin/t3"
  link_target=$(readlink "$link" || true)
  if [[ ! -e $link && ! -L $link ]] || [[ $link_target == "/usr/bin/t3" || $link_target == "/usr/bin/t3-nightly" ]]; then
    mkdir -p "$(dirname "$link")"
    ln -sfn "$launcher" "$link"
  fi

  mv -f "$download" "$T3CODE_APPIMAGE"
}

case "${1:-}" in
detect)
  [[ -f $T3CODE_APPIMAGE ]]
  ;;
install)
  channel="${ANARCHY_T3CODE_CHANNEL:-}"
  if [[ -z $channel ]]; then
    if [[ -t 0 ]]; then
      stable=$(anarchy-i18n t3code.stable)
      nightly=$(anarchy-i18n t3code.nightly)
      choice=$(gum choose --header "$(anarchy-i18n t3code.selectChannel)" "$stable" "$nightly") || exit 130
      [[ $choice == "$nightly" ]] && channel="nightly" || channel="stable"
    else
      channel="stable"
    fi
  fi
  echo "Installing T3 Code..."
  install_appimage "$channel"
  mkdir -p "$T3CODE_STATE_DIR"
  if [[ ! -f $HOME/.local/state/anarchy/current/theme/t3code.json ]]; then
    anarchy-theme-refresh || true
  fi
  anarchy-theme-set-t3code || true
  t3_cli theme set anarchy --base-dir "$T3CODE_HOME" || true
  if [[ ${ANARCHY_T3CODE_NO_LAUNCH:-0} != "1" ]]; then
    echo "Opening T3 Code..."
    setsid uwsm-app -- gtk-launch t3code >/dev/null 2>&1 &
  fi
  echo ""
  echo "T3 Code has been installed. It updates itself; switch between Stable and Nightly in its settings."
  ;;
update)
  install_appimage "${ANARCHY_T3CODE_CHANNEL:-stable}"
  ;;
remove)
  echo "Removing T3 Code..."
  case $(readlink "$HOME/.local/bin/t3" || true) in
  "$HOME/.t3/bin/t3" | /usr/bin/t3 | /usr/bin/t3-nightly) rm -f "$HOME/.local/bin/t3" ;;
  esac
  rm -f \
    "$HOME/.local/share/applications/t3code.desktop" \
    "$HOME/.local/share/applications/com.t3tools.T3Code.desktop" \
    "$HOME/.local/share/icons/com.t3tools.T3Code.desktop.png" \
    "$HOME"/.local/share/icons/hicolor/*/apps/t3code.png
  update-desktop-database "$HOME/.local/share/applications" &>/dev/null || true
  rm -rf \
    "$HOME/.local/share/t3code" \
    "$HOME/.cache/t3code-updater" \
    "$HOME/.config/t3code" \
    "$HOME/.config/t3code-v2" \
    "$HOME/.t3"
  rm -f "$HOME/.config/t3code-flags.conf"
  echo ""
  echo "T3 Code has been removed."
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
