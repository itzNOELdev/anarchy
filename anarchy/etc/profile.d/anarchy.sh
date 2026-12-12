[ -r /usr/share/anarchy/default/shell/common/env-bootstrap ] || return 0
. /usr/share/anarchy/default/shell/common/env-bootstrap

# On Fedora, /etc/bashrc also sources profile.d for non-login shells.
if [ -r /usr/share/anarchy/build-id ]; then
  case "${BASH_VERSION:+bash}:$-" in
    bash:*i*) . "$ANARCHY_PATH/default/bash/rc" ;;
  esac
fi
