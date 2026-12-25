#!/bin/bash

# Shared helper sourced by anarchy-software and by installers that use Homebrew.

# Puts brew on PATH, where it may not be yet right after it was installed. With
# --offer and somebody at the terminal, asks to install it for the named software;
# declining is a cancellation (130), so no failure is shown for it.
require_brew() {
  local offer=false
  if [[ $1 == "--offer" ]]; then
    offer=true
    shift
  fi
  local name=$1 brew_bin=${ANARCHY_BREW_PREFIX:-/home/linuxbrew/.linuxbrew}/bin

  if ! type -P brew >/dev/null 2>&1 && [[ -x $brew_bin/brew ]]; then
    PATH="$brew_bin:$PATH"
  fi
  if type -P brew >/dev/null 2>&1; then
    return 0
  fi

  if $offer && [[ -t 0 ]]; then
    gum confirm --affirmative "$(anarchy-i18n install.brewConfirm)" --negative "$(anarchy-i18n common.cancel)" \
      "$(anarchy-i18n install.brewNeeded "$name")" || return 130
    # The question it would ask is the one just answered.
    brew-install <<<"y" || return 1
    PATH="$brew_bin:$PATH"
    if type -P brew >/dev/null 2>&1; then
      return 0
    fi
  fi

  echo "$name needs Homebrew. Run 'brew-install' first." >&2
  return 3
}
