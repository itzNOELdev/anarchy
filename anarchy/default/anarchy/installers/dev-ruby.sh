#!/bin/bash
set -euo pipefail

ruby_dir=${XDG_DATA_HOME:-$HOME/.local/share}/mise/installs/ruby

case "${1:-}" in
detect)
  [[ -d $ruby_dir ]]
  ;;
install)
  echo -e "Installing Ruby on Rails...\n"
  mise settings add ruby.compile false
  mise settings add idiomatic_version_file_enable_tools ruby
  mise use --global ruby@latest
  grep -qxF "gem: --no-document" ~/.gemrc 2>/dev/null || echo "gem: --no-document" >>~/.gemrc
  mise x ruby -- gem install rails --no-document
  anarchy-software-note "You can now run: rails new myproject"
  ;;
update)
  echo "Updating Ruby on Rails..."
  mise upgrade ruby
  ;;
remove)
  echo -e "Removing Ruby...\n"
  mise uninstall ruby --all >/dev/null 2>&1 || true
  mise rm -g ruby >/dev/null 2>&1 || true
  # Only the line the install added: the rest of the file is the user's.
  if [[ -f $HOME/.gemrc ]]; then
    sed -i --follow-symlinks '/^gem: --no-document$/d' "$HOME/.gemrc"
    [[ -s $HOME/.gemrc || -L $HOME/.gemrc ]] || rm -f "$HOME/.gemrc"
  fi
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
