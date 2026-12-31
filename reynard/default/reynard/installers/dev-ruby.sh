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
  mise x ruby -- gem install rails --no-document
  reynard-software-note "You can now run: rails new myproject"
  ;;
update)
  echo "Updating Ruby on Rails..."
  mise upgrade ruby
  ;;
remove)
  echo -e "Removing Ruby...\n"
  mise uninstall ruby --all >/dev/null 2>&1 || true
  mise rm -g ruby >/dev/null 2>&1 || true
  ;;
*)
  echo "Usage: $0 <detect|install|update|remove>" >&2
  exit 1
  ;;
esac
