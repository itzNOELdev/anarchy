#!/bin/bash
# Development: containers, compilers and their tools.
source /ctx/common.sh
has dx || exit 0

# Docker, with podman's tools and LXC beside it.
CONTAINERS=(
  docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  skopeo buildah podman-machine lxc criu lxcfs lxc-libs lxc-templates
)

# rootlesskit runs both rootless docker and rootless nerdctl, whose launcher needs
# slirp4netns. `nerdctl build` talks to docker-buildkit.
NERDCTL=(
  nerdctl rootlesskit slirp4netns fuse-overlayfs docker-buildkit stargz-snapshotter
  containernetworking-plugins
)

COCKPIT=(
  cockpit cockpit-ws cockpit-files cockpit-bridge cockpit-ostree cockpit-podman
  cockpit-system cockpit-selinux cockpit-storaged cockpit-machines cockpit-ws-selinux
  cockpit-networkmanager
)

TOOLS=(
  doxygen gcc-c++ diffstat systemtap patchutils subversion glibc-devel libxcrypt-compat
  pkgconf-pkg-config jq yq tmux ncdu direnv hyperfine gitleaks git-annex git-delta
  git-crypt difftastic git-filter-repo musl-gcc musl-libc musl-devel musl-filesystem
  musl-libc-static act yamllint waydroid shellcheck android-tools markdownlint-cli2
)

FILE_SYSTEMS=(
  ifuse bindfs jmtpfs nbdfuse chunkfs gphotofs fuse-zip fuse-afp apfs-fuse s3fs-fuse
  fuse-encfs erofs-fuse fuse-sshfs squashfuse archivemount fuse-bcachefs fuse-dislocker
)

MEDIA=(
  alsa-tools pipewire-utils gstreamer1-plugins-bad-opencv
  gstreamer1-plugins-bad-fluidsynth
)

install_rpms "${CONTAINERS[@]}" "${NERDCTL[@]}" "${COCKPIT[@]}" "${TOOLS[@]}" "${FILE_SYSTEMS[@]}" \
  "${MEDIA[@]}"

# dockerd-rootless.sh, which the user's docker.service starts, is only in
# Docker's docker-ce-rootless-extras. That package brings a rootlesskit of its
# own and conflicts with Fedora's, which nerdctl needs, so only the script is
# taken from it, once Docker's signature is checked in a keyring of its own.
work=$(mktemp -d)
# shellcheck disable=SC2016 # dnf fills these in
dnf5 download -y --destdir "$work" \
  --repofrompath='docker-ce-upstream,https://download.docker.com/linux/fedora/$releasever/$basearch/stable' \
  --repo=docker-ce-upstream \
  "docker-ce-rootless-extras-$(rpm -q --qf '%{VERSION}-%{RELEASE}' docker-ce)"
curl -fsSL --retry 3 https://download.docker.com/linux/fedora/gpg -o "$work/docker.gpg"
mkdir "$work/rpmdb"
rpmkeys --dbpath "$work/rpmdb" --import "$work/docker.gpg"
rpmkeys --dbpath "$work/rpmdb" --checksig "$work"/docker-ce-rootless-extras-*.rpm
rpm2archive -n - <"$(echo "$work"/docker-ce-rootless-extras-*.rpm)" | tar -xC "$work" ./usr/bin/dockerd-rootless.sh
install -m755 "$work/usr/bin/dockerd-rootless.sh" /usr/bin/
rm -r "$work"
# The user's docker.service sets this so that nerdctl can run beside it. Better
# to fail here than at somebody's login.
grep -q CONTAINERD_ROOTLESS_ROOTLESSKIT_STATE_DIR /usr/bin/dockerd-rootless.sh
