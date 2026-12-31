# Resolve a shipped example and its corresponding user override.

reynard_config_paths() {
  if (( $# != 1 )); then
    printf 'Usage: %s <surface>\n' "${0##*/}" >&2
    return 2
  fi
  local surface=${1:-}
  if [[ -z $surface || $surface == /* || /$surface/ == */../* ]]; then
    printf 'Invalid config path: %s\n' "$surface" >&2
    return 1
  fi

  case $surface in
  hypr/hyprland | hypr/early | hypr/monitors | hypr/input | hypr/bindings | hypr/looknfeel | hypr/autostart)
    surface+=.lua
    ;;
  xcompose)
    example_config="$REYNARD_PATH/default/xcompose"
    user_config="${XDG_CONFIG_HOME:-$HOME/.config}/XCompose"
    return
    ;;
  esac

  example_config="$REYNARD_PATH/config/$surface"
  user_config="${XDG_CONFIG_HOME:-$HOME/.config}/$surface"
  if [[ ! -f $example_config ]]; then
    printf 'Unknown configuration surface: %s\n' "$surface" >&2
    return 1
  fi
}
