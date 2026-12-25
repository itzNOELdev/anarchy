#!/bin/bash
# Sourced by test/bootc-vm after SSH starts. Tests real software installs and
# removals as seasoned: one each via Flatpak, Mise, Brew, and an installer script.

source "$(dirname -- "${BASH_SOURCE[0]}")/desktop.sh"

expect() {
  local description=$1
  shift
  if "$@"; then
    printf 'ok - %s\n' "$description"
  else
    printf 'not ok - %s\n' "$description" >&2
    return 1
  fi
}

software_failures=0
check() {
  expect "$@" || software_failures=$((software_failures + 1))
}

assert_status() {
  local id=$1 expected=$2 actual
  actual=$(session_vm bash -ec 'cd "$HOME" && anarchy-software status "$1"' bash "$id")
  if [[ $actual != "$expected" ]]; then
    printf 'status for %s: expected %s, got %s\n' "$id" "$expected" "$actual" >&2
    return 1
  fi
}

session_user=seasoned
root_vm /usr/share/anarchy/bin/anarchy-system-login "$session_user"
root_vm systemctl restart greetd
expect "greetd shows the Anarchy greeter" wait_for 100 greeter_visible
sleep 2
type_password
expect "seasoned reaches the desktop" wait_for 100 shell_ready

# Ensure seasoned owns a Homebrew prefix so seasoned can test brew install/remove
# without wheel sudo privileges.
root_vm bash -ec '
  install -d -o seasoned -g seasoned /home/linuxbrew/.linuxbrew
  git clone --depth=1 https://github.com/Homebrew/brew /home/linuxbrew/.linuxbrew/Homebrew
  install -d -o seasoned -g seasoned /home/linuxbrew/.linuxbrew/bin /home/linuxbrew/.linuxbrew/etc /home/linuxbrew/.linuxbrew/include /home/linuxbrew/.linuxbrew/lib /home/linuxbrew/.linuxbrew/opt /home/linuxbrew/.linuxbrew/sbin /home/linuxbrew/.linuxbrew/share /home/linuxbrew/.linuxbrew/var/homebrew/linked /home/linuxbrew/.linuxbrew/Caskroom /home/linuxbrew/.linuxbrew/Cellar
  ln -sf ../Homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew
  chown -R seasoned:seasoned /home/linuxbrew
'

# 1. Flatpak (moonlight -> com.moonlight_stream.Moonlight, user scope)
session_vm anarchy-software install moonlight
check "Flatpak installs moonlight for seasoned" assert_status moonlight "installed (user)"
session_vm anarchy-software remove moonlight
check "Flatpak removes moonlight cleanly" assert_status moonlight "not installed"

# 2. Mise (bun)
session_vm anarchy-software install bun
check "Mise installs bun for seasoned" assert_status bun "installed (mise)"
session_vm anarchy-software remove bun
check "Mise removes bun cleanly" assert_status bun "not installed"

# 3. Brew (elixir)
session_vm bash -ec 'cd "$HOME" && anarchy-software install elixir'
check "Brew installs Elixir for seasoned" assert_status elixir "installed (brew)"
session_vm bash -ec 'cd "$HOME" && anarchy-software remove elixir'
check "Brew removes Elixir cleanly" assert_status elixir "not installed"

# 4. Installer script (font-fira)
session_vm bash -ec 'cd "$HOME" && anarchy-software install font-fira'
check "Installer script installs Fira Code for seasoned" assert_status font-fira "installed (installer)"
session_vm bash -ec 'cd "$HOME" && anarchy-software remove font-fira'
check "Installer script removes Fira Code cleanly" assert_status font-fira "not installed"

(( software_failures == 0 ))
