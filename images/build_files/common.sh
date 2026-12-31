# shellcheck shell=bash disable=SC2034
# Read first by every script that builds the image.
set -ouex pipefail
shopt -s inherit_errexit
source /ctx/date.sh

# Whether this image has a part: gx or dx, which IMAGE_NAME names, or nvidia,
# which is at its end.
has() {
  case "$1" in
  nvidia) [[ $IMAGE_NAME == *-nvidia ]] ;;
  *) [[ ${IMAGE_NAME%-nvidia} == "anarchy-$1" ]] ;;
  esac
}

# What was downloaded stays in the build's cache, for the next build here.
install_rpms() {
  local exclude=()
  # nvidia.sh takes it out. The packages every image has are installed before
  # IMAGE_NAME is set.
  if [[ ${IMAGE_NAME:-} == *-nvidia ]]; then
    exclude=(--exclude=nvidia-gpu-firmware)
  fi
  dnf5 install -y --setopt=keepcache=True "${exclude[@]}" "$@"
}

# The packages of kernel modules for the kernel in the image, and no other.
kernel=$(rpm -q kernel --queryformat '%{VERSION}-%{RELEASE}.%{ARCH}')
kmods() {
  printf "kmod-%s-$kernel\n" "$@"
}
