#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/base-test.sh"

# Completes the words given, with the last one being typed, against this
# checkout's commands, and prints the candidates one per line.
complete_words() {
  PATH="$ROOT/bin:$PATH" bash -c '
    source "$1"
    shift
    COMP_WORDS=("$@")
    COMP_CWORD=$(( $# - 1 ))
    _anarchy_complete
    printf "%s\n" "${COMPREPLY[@]}"
  ' bash "$ROOT/default/bash/completions" "$@"
}

complete_zsh_words() {
  zsh -fc '
    autoload -Uz "$ANARCHY_PATH/default/zsh/completions/_anarchy"
    words=("$@")
    CURRENT=$#
    PREFIX=${words[CURRENT]}
    compadd() {
      [[ $1 == -- ]] && shift
      printf "%s\n" "$@"
    }
    _files() { return 1; }
    _anarchy
  ' zsh "$@"
}

if command -v zsh >/dev/null; then
  zsh_groups=$(complete_zsh_words anarchy "") || fail "zsh completes Anarchy groups"
  router_groups=$(anarchy --help | sed -n '/^Groups:/,$s/^  \([a-z][a-z-]*\)  .*/\1/p')
  [[ -n $router_groups ]] || fail "the Anarchy router lists its groups"
  missing=$(comm -23 <(sort -u <<<"$router_groups") <(sort -u <<<"$zsh_groups"))
  [[ -z $missing ]] || fail "zsh completion offers every router group" "$missing"
  pass "zsh completion offers every router group"

  theme_home=$(mktemp -d)
  mkdir -p "$theme_home/.config/anarchy/themes/Two Words"
  zsh_theme=$(HOME="$theme_home" complete_zsh_words anarchy theme set 'Two\ W') || true
  rm -rf "$theme_home"
  [[ $zsh_theme == "Two Words" ]] || fail "zsh completes a dynamic value with an escaped space" "$zsh_theme"
  pass "zsh completes a dynamic value with an escaped space"
else
  skip "Anarchy completion in zsh (zsh unavailable)"
fi

# anarchy system has subcommands of its own (lock, stats, ...) and also takes
# suspend, logout, reboot, firmware, and shutdown as arguments.
system=$(complete_words anarchy system "")
for word in lock suspend logout reboot firmware shutdown; do
  grep -qx "$word" <<<"$system" || fail "anarchy system completes $word" "$system"
done
[[ -z $(complete_words anarchy reboot "") && -z $(complete_words anarchy suspend "") ]] ||
  fail "top-level system action aliases do not re-offer system actions"
pass "anarchy system completes its arguments beside its subcommands"

hybrid=$(complete_words anarchy toggle hybrid "")
[[ -z $hybrid ]] || fail "hidden nested commands exclude both their name and parent choices" "$hybrid"
pass "hidden nested commands exclude both their name and parent choices"

flag=$(complete_words anarchy toggle test-feature "")
for word in toggle on off; do
  grep -qx "$word" <<<"$flag" || fail "feature flags still complete the $word action" "$flag"
done
pass "feature flags still complete their actions"

# anarchy reboot is an alias route with no binary of its own.
re=$(complete_words anarchy re)
grep -qx reboot <<<"$re" || fail "anarchy re completes the reboot alias" "$re"
grep -qx restart <<<"$re" || fail "anarchy re still completes restart" "$re"
# Some commands spell a single route as anarchy:alias=.
plugin=$(complete_words anarchy plugin "")
for word in install rm; do
  grep -qx "$word" <<<"$plugin" || fail "anarchy plugin completes the $word alias" "$plugin"
done
pass "alias routes complete like commands"

camera_words=$(complete_words anarchy camera "")
grep -qx "brightness" <<<"$camera_words" || fail "anarchy camera completes declared subcommands" "$camera_words"
! grep -qxE 'guard|relay' <<<"$camera_words" || fail "anarchy camera hides internal subcommands" "$camera_words"
pass "declared subcommands complete and hidden commands are omitted"

preset=$(complete_words anarchy audio mv7plus preset "")
grep -qx "factory" <<<"$preset" || fail "anarchy audio mv7plus preset completes its choices" "$preset"
pass "declared subcommands complete their own arguments"

camera=$(complete_words anarchy camera set "")
camera_more=$(complete_words anarchy camera set brightness=0 "")
tuning=$(complete_words anarchy camera tuning set "")
[[ -z $camera && -z $camera_more && -z $tuning ]] ||
  fail "free-form placeholders are not offered as completions" "$camera $camera_more $tuning"
pass "free-form placeholders are not offered as completions"

provider=$(complete_words anarchy agent make --provider "")
[[ -z $provider ]] || fail "a pipe joining options does not complete a placeholder or another option" "$provider"
pass "a pipe joining options does not complete a placeholder or another option"

formats=$(complete_words anarchy region formats "" | sort)
[[ $formats == $'default\nlist' ]] ||
  fail "a choice group completes literals and skips placeholders" "$formats"
pass "a choice group completes literals and skips placeholders"

input_method=$(complete_words anarchy input method "")
grep -qx status <<<"$input_method" && grep -qx cycle <<<"$input_method" ||
  fail "a choice group that goes on past its first word still completes its literals" "$input_method"
pass "a choice group that goes on past its first word still completes its literals"

font=$(complete_words anarchy dev font list --font "")
font_codepoint=$(complete_words anarchy dev font add mark mark.svg --codepoint "")
[[ -z $font && -z $font_codepoint ]] ||
  fail "font options leave paths and codepoints to default completion" "$font $font_codepoint"
pass "font options leave paths and codepoints to default completion"

ethernet=$(complete_words anarchy network ethernet connect "")
eth_profile=$(complete_words anarchy network ethernet forget "")
wifi_profile=$(complete_words anarchy network wifi forget "")
[[ -z $ethernet && -z $eth_profile && -z $wifi_profile ]] ||
  fail "network commands omit placeholder names" "$ethernet $eth_profile $wifi_profile"
pass "network commands omit placeholder names"

bluetooth=$(complete_words anarchy bluetooth "")
for word in on off toggle; do
  grep -qx "$word" <<<"$bluetooth" || fail "anarchy bluetooth completes $word" "$bluetooth"
done
pass "bare choices complete separately"

# Commands moved via anarchy:group= and alias routes complete both their routes
# and their own arguments.
top=$(complete_words anarchy "")
grep -qx "share" <<<"$top" || fail "top-level completion includes group-moved share" "$top"
share=$(complete_words anarchy share "")
for word in clipboard file folder; do
  grep -qx "$word" <<<"$share" || fail "anarchy share completes $word" "$share"
done
grep -qx "region" <<<"$(complete_words anarchy screenshot "")" || fail "anarchy screenshot alias completes its arguments"
grep -qx "copy" <<<"$(complete_words anarchy screenshot region "")" || fail "anarchy screenshot alias completes second arguments"
pass "group-moved commands and aliases complete their routes and arguments"

# Optional leading flags do not hide positional choices, and value-taking flags
# consume their value before positional completion resumes.
kbd=$(complete_words anarchy brightness keyboard "")
for word in mute up down cycle off restore; do
  grep -qx "$word" <<<"$kbd" || fail "anarchy brightness keyboard completes $word" "$kbd"
done
kbd_no_osd=$(complete_words anarchy brightness keyboard --no-osd "")
grep -qx "up" <<<"$kbd_no_osd" && ! grep -qx "mute" <<<"$kbd_no_osd" ||
  fail "anarchy brightness keyboard --no-osd completes positional choices without sibling commands" "$kbd_no_osd"
grep -qx "theme" <<<"$(complete_words anarchy agent make "")" || fail "anarchy agent make completes positional choices past optional flags"
[[ -z $(complete_words anarchy agent make --agent "") ]] || fail "value-taking flag leaves its value to default completion"
grep -qx "theme" <<<"$(complete_words anarchy agent make --agent claude "")" || fail "positional choices resume after a flag value"
grep -qx "90" <<<"$(complete_words anarchy hyprland monitor rotate --monitor DP-1 "")" || fail "rotate completes angles after --monitor value"
grep -qx "on" <<<"$(complete_words anarchy crash mute hyprland "")" || fail "crash mute completes actions past optional [--]"
# Scoped flags, from a usage line written for the purpose.
scoped_bin=$(mktemp -d)
printf '#!/bin/bash\n# anarchy:args=[--available] [--check] | status | install [--no-fallback] [--prefer PKGBASE]\n' >"$scoped_bin/anarchy-scoped"
scoped_flags=$(bash -c 'source "$1"; _anarchy_complete_from_usage "$2" -' bash "$ROOT/default/bash/completions" "$scoped_bin/anarchy-scoped")
grep -qx -- "--available" <<<"$scoped_flags" && ! grep -qx -- "--prefer" <<<"$scoped_flags" ||
  fail "flag completion only offers flags valid at the current subcommand" "$scoped_flags"
grep -qx -- "--prefer" <<<"$(bash -c 'source "$1"; _anarchy_complete_from_usage "$2" - install' bash "$ROOT/default/bash/completions" "$scoped_bin/anarchy-scoped")" ||
  fail "subcommand flags complete after typing the subcommand"
rm -rf "$scoped_bin"
pass "optional leading flags preserve positional and scoped flag completion"

source "$ROOT/default/bash/completions"
export PATH="$ROOT/bin:$PATH"

shopt -s nullglob
COMP_WORDS=(anarchy th)
COMP_CWORD=1
_anarchy_complete
(( ${#COMPREPLY[@]} > 0 )) || fail "_anarchy_complete exercised completion candidates"
shopt -q nullglob || fail "_anarchy_complete preserves enabled nullglob"
pass "_anarchy_complete preserves enabled nullglob"

shopt -u nullglob
COMP_WORDS=(anarchy th)
COMP_CWORD=1
_anarchy_complete
(( ${#COMPREPLY[@]} > 0 )) || fail "_anarchy_complete exercised completion candidates"
! shopt -q nullglob || fail "_anarchy_complete keeps disabled nullglob unset"
pass "_anarchy_complete keeps disabled nullglob unset"

COMP_WORDS=(anarchy system tiny "")
COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
_anarchy_complete
[[ " ${COMPREPLY[*]} " == *" on "* && " ${COMPREPLY[*]} " == *" off "* && " ${COMPREPLY[*]} " == *" status "* ]] ||
  fail "anarchy system tiny completes on, off, and status" "${COMPREPLY[*]}"
pass "an optional choice of subcommands completes without its brackets"

COMP_WORDS=(anarchy theme set tokyo)
COMP_CWORD=3
_anarchy_complete
[[ " ${COMPREPLY[*]} " == *" tokyo-night "* ]] || fail "anarchy theme set completes theme names" "${COMPREPLY[*]}"
pass "anarchy theme set completes theme names"

COMP_WORDS=(anarchy theme set '"tok')
COMPREPLY=()
_anarchy_complete
[[ " ${COMPREPLY[*]} " == *" tokyo-night "* ]] || fail "anarchy theme set completes after an opening quote" "${COMPREPLY[*]}"
pass "anarchy theme set completes after an opening quote"

# Tiny's launcher asks anarchy-cmd-complete for what Tab offers after the words
# typed so far, the last one the word being completed.
[[ $'\n'$("$ROOT/bin/anarchy-cmd-complete" theme set "")$'\n' == *$'\n'tokyo-night$'\n'* ]] ||
  fail "anarchy-cmd-complete offers what Tab offers"
pass "anarchy-cmd-complete offers what Tab offers"
