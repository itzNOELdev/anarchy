# shellcheck shell=bash disable=SC2034
# Read first by every script that builds the image.
set -ouex pipefail
shopt -s inherit_errexit

# Whether this image has a part. IMAGE_NAME names the flavour, with -nvidia at
# its end or not. vx has all of dx, and ax has dx, vx and ai.
has() {
  local flavour=${IMAGE_NAME%-nvidia}
  case "$1:${flavour#anarchy}" in
  dx:-dx | dx:-vx | dx:-ax | vx:-vx | vx:-ax | ai:-ai | ai:-ax | gx:-gx) return 0 ;;
  nvidia:*) [[ $IMAGE_NAME == *-nvidia ]] ;;
  # CUDA is for the images people compute on.
  cuda:-dx | cuda:-vx | cuda:-ai | cuda:-ax) has nvidia ;;
  *) return 1 ;;
  esac
}

# What was downloaded stays in the build's cache, for the next build here.
install_rpms() {
  dnf5 install -y --setopt=keepcache=True "$@"
}

# The packages of kernel modules for the kernel in the image, and no other.
kernel=$(rpm -q kernel --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')
kmods() {
  printf "kmod-%s-$kernel\n" "$@"
}
