# Run after Fedora's colorls profile. /etc/bashrc sources profile.d for
# non-login Bash, and /etc/profile does so for login shells.
case "${BASH_VERSION:+bash}:$-" in
  bash:*i*) . "$ANARCHY_PATH/default/bash/rc" ;;
esac
