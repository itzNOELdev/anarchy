#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

# Completes the words given, with the last one being typed, against this
# checkout's commands, and prints the candidates one per line.
complete_words() {
  PATH="/usr/bin:/bin" bash -c '
    source "$1"
    shift
    COMP_WORDS=("$@")
    COMP_CWORD=$(( $# - 1 ))
    _reynard_complete
    printf "%s\n" "${COMPREPLY[@]}"
  ' bash "$ROOT/default/bash/completions" "$@"
}

complete_zsh_words() {
  zsh -fc '
    autoload -Uz "$REYNARD_PATH/default/zsh/completions/_reynard"
    words=("$@")
    CURRENT=$#
    PREFIX=${words[CURRENT]}
    compadd() {
      [[ $1 == -- ]] && shift
      printf "%s\n" "$@"
    }
    _files() { return 1; }
    _reynard
  ' zsh "$@"
}

if command -v zsh >/dev/null; then
  zsh_groups=$(complete_zsh_words reynard "") || fail "zsh completes Reynard groups"
  router_groups=$(reynard --help | sed -n '/^Groups:/,$s/^  \([a-z][a-z-]*\)  .*/\1/p')
  [[ -n $router_groups ]] || fail "the Reynard router lists its groups"
  missing=$(comm -23 <(sort -u <<<"$router_groups") <(sort -u <<<"$zsh_groups"))
  [[ -z $missing ]] || fail "zsh completion offers every router group" "$missing"
  pass "zsh completion offers every router group"

  theme_home=$(mktemp -d)
  mkdir -p "$theme_home/.config/reynard/themes/Two Words"
  printf 'accent = "#7aa2f7"\n' >"$theme_home/.config/reynard/themes/Two Words/dark.toml"
  zsh_theme=$(HOME="$theme_home" complete_zsh_words reynard theme set 'Two\ W') || true
  rm -rf "$theme_home"
  [[ $zsh_theme == "Two Words" ]] || fail "zsh completes a dynamic value with an escaped space" "$zsh_theme"
  pass "zsh completes a dynamic value with an escaped space"
else
  skip "Reynard completion in zsh (zsh unavailable)"
fi

# reynard system has subcommands of its own (lock, stats, ...) and also takes
# suspend, logout, reboot, firmware, and shutdown as arguments.
system=$(complete_words reynard system "")
for word in lock suspend logout reboot firmware shutdown; do
  grep -qx "$word" <<<"$system" || fail "reynard system completes $word" "$system"
done
[[ -z $(complete_words reynard reboot "") && -z $(complete_words reynard suspend "") ]] ||
  fail "top-level system action aliases do not re-offer system actions"
pass "reynard system completes its arguments beside its subcommands"

nested=$(complete_words reynard toggle input "")
[[ -z $nested ]] || fail "hidden nested commands exclude both their name and parent choices" "$nested"
pass "hidden nested commands exclude both their name and parent choices"

flag=$(complete_words reynard toggle test-feature "")
for word in toggle on off; do
  grep -qx "$word" <<<"$flag" || fail "feature flags still complete the $word action" "$flag"
done
pass "feature flags still complete their actions"

# reynard reboot is an alias route with no binary of its own.
re=$(complete_words reynard re)
grep -qx reboot <<<"$re" || fail "reynard re completes the reboot alias" "$re"
grep -qx restart <<<"$re" || fail "reynard re still completes restart" "$re"
# Some commands spell a single route as reynard:alias=.
plugin=$(complete_words reynard plugin "")
for word in install rm; do
  grep -qx "$word" <<<"$plugin" || fail "reynard plugin completes the $word alias" "$plugin"
done
pass "alias routes complete like commands"

camera_words=$(complete_words reynard camera "")
grep -qx "brightness" <<<"$camera_words" || fail "reynard camera completes declared subcommands" "$camera_words"
! grep -qxE 'guard|relay' <<<"$camera_words" || fail "reynard camera hides internal subcommands" "$camera_words"
pass "declared subcommands complete and hidden commands are omitted"

preset=$(complete_words reynard audio mv7plus preset "")
grep -qx "factory" <<<"$preset" || fail "reynard audio mv7plus preset completes its choices" "$preset"
pass "declared subcommands complete their own arguments"

camera=$(complete_words reynard camera set "")
camera_more=$(complete_words reynard camera set brightness=0 "")
tuning=$(complete_words reynard camera tuning set "")
[[ -z $camera && -z $camera_more && -z $tuning ]] ||
  fail "free-form placeholders are not offered as completions" "$camera $camera_more $tuning"
pass "free-form placeholders are not offered as completions"

provider=$(complete_words reynard agent make --provider "")
[[ -z $provider ]] || fail "a pipe joining options does not complete a placeholder or another option" "$provider"
pass "a pipe joining options does not complete a placeholder or another option"

formats=$(complete_words reynard region formats "" | sort)
[[ $formats == $'default\nlist' ]] ||
  fail "a choice group completes literals and skips placeholders" "$formats"
pass "a choice group completes literals and skips placeholders"

input_method=$(complete_words reynard input method "")
grep -qx status <<<"$input_method" && grep -qx cycle <<<"$input_method" ||
  fail "a choice group that goes on past its first word still completes its literals" "$input_method"
pass "a choice group that goes on past its first word still completes its literals"

font=$(complete_words reynard dev font list --font "")
font_codepoint=$(complete_words reynard dev font add mark mark.svg --codepoint "")
[[ -z $font && -z $font_codepoint ]] ||
  fail "font options leave paths and codepoints to default completion" "$font $font_codepoint"
pass "font options leave paths and codepoints to default completion"

ethernet=$(complete_words reynard network ethernet connect "")
eth_profile=$(complete_words reynard network ethernet forget "")
wifi_profile=$(complete_words reynard network wifi forget "")
[[ -z $ethernet && -z $eth_profile && -z $wifi_profile ]] ||
  fail "network commands omit placeholder names" "$ethernet $eth_profile $wifi_profile"
pass "network commands omit placeholder names"

bluetooth=$(complete_words reynard bluetooth "")
for word in on off toggle; do
  grep -qx "$word" <<<"$bluetooth" || fail "reynard bluetooth completes $word" "$bluetooth"
done
pass "bare choices complete separately"

# Commands moved via reynard:group= and alias routes complete both their routes
# and their own arguments.
top=$(complete_words reynard "")
grep -qx "share" <<<"$top" || fail "top-level completion includes group-moved share" "$top"
share=$(complete_words reynard share "")
for word in clipboard file folder; do
  grep -qx "$word" <<<"$share" || fail "reynard share completes $word" "$share"
done
grep -qx "region" <<<"$(complete_words reynard screenshot "")" || fail "reynard screenshot alias completes its arguments"
grep -qx "copy" <<<"$(complete_words reynard screenshot region "")" || fail "reynard screenshot alias completes second arguments"
pass "group-moved commands and aliases complete their routes and arguments"

# Optional leading flags do not hide positional choices, and value-taking flags
# consume their value before positional completion resumes.
kbd=$(complete_words reynard brightness keyboard "")
for word in mute up down cycle off restore; do
  grep -qx "$word" <<<"$kbd" || fail "reynard brightness keyboard completes $word" "$kbd"
done
kbd_no_osd=$(complete_words reynard brightness keyboard --no-osd "")
grep -qx "up" <<<"$kbd_no_osd" && ! grep -qx "mute" <<<"$kbd_no_osd" ||
  fail "reynard brightness keyboard --no-osd completes positional choices without sibling commands" "$kbd_no_osd"
grep -qx "theme" <<<"$(complete_words reynard agent make "")" || fail "reynard agent make completes positional choices past optional flags"
[[ -z $(complete_words reynard agent make --agent "") ]] || fail "value-taking flag leaves its value to default completion"
grep -qx "theme" <<<"$(complete_words reynard agent make --agent claude "")" || fail "positional choices resume after a flag value"
grep -qx "90" <<<"$(complete_words reynard hyprland monitor rotate --monitor DP-1 "")" || fail "rotate completes angles after --monitor value"
grep -qx "on" <<<"$(complete_words reynard crash mute hyprland "")" || fail "crash mute completes actions past optional [--]"
# Scoped flags, from a usage line written for the purpose.
scoped_bin=$(mktemp -d)
printf '#!/bin/bash\n# reynard:args=[--available] [--check] | status | install [--no-fallback] [--prefer PKGBASE]\n' >"$scoped_bin/reynard-scoped"
scoped_flags=$(bash -c 'source "$1"; _reynard_complete_from_usage "$2" -' bash "$ROOT/default/bash/completions" "$scoped_bin/reynard-scoped")
grep -qx -- "--available" <<<"$scoped_flags" && ! grep -qx -- "--prefer" <<<"$scoped_flags" ||
  fail "flag completion only offers flags valid at the current subcommand" "$scoped_flags"
grep -qx -- "--prefer" <<<"$(bash -c 'source "$1"; _reynard_complete_from_usage "$2" - install' bash "$ROOT/default/bash/completions" "$scoped_bin/reynard-scoped")" ||
  fail "subcommand flags complete after typing the subcommand"
rm -rf "$scoped_bin"
pass "optional leading flags preserve positional and scoped flag completion"

source "$ROOT/default/bash/completions"
export PATH="$ROOT/bin:$PATH"

shopt -s nullglob
COMP_WORDS=(reynard th)
COMP_CWORD=1
_reynard_complete
(( ${#COMPREPLY[@]} > 0 )) || fail "_reynard_complete exercised completion candidates"
shopt -q nullglob || fail "_reynard_complete preserves enabled nullglob"
pass "_reynard_complete preserves enabled nullglob"

shopt -u nullglob
COMP_WORDS=(reynard th)
COMP_CWORD=1
_reynard_complete
(( ${#COMPREPLY[@]} > 0 )) || fail "_reynard_complete exercised completion candidates"
! shopt -q nullglob || fail "_reynard_complete keeps disabled nullglob unset"
pass "_reynard_complete keeps disabled nullglob unset"

COMP_WORDS=(reynard system tiny "")
COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
_reynard_complete
[[ " ${COMPREPLY[*]} " == *" on "* && " ${COMPREPLY[*]} " == *" off "* && " ${COMPREPLY[*]} " == *" status "* ]] ||
  fail "reynard system tiny completes on, off, and status" "${COMPREPLY[*]}"
pass "an optional choice of subcommands completes without its brackets"

COMP_WORDS=(reynard theme set tokyo)
COMP_CWORD=3
_reynard_complete
[[ " ${COMPREPLY[*]} " == *" tokyo-night "* ]] || fail "reynard theme set completes theme names" "${COMPREPLY[*]}"
pass "reynard theme set completes theme names"

COMP_WORDS=(reynard theme set '"tok')
COMPREPLY=()
_reynard_complete
[[ " ${COMPREPLY[*]} " == *" tokyo-night "* ]] || fail "reynard theme set completes after an opening quote" "${COMPREPLY[*]}"
pass "reynard theme set completes after an opening quote"

# Tiny's launcher asks reynard-cmd-complete for what Tab offers after the words
# typed so far, the last one the word being completed.
[[ $'\n'$("$ROOT/bin/reynard-cmd-complete" theme set "")$'\n' == *$'\n'tokyo-night$'\n'* ]] ||
  fail "reynard-cmd-complete offers what Tab offers"
pass "reynard-cmd-complete offers what Tab offers"
