#!/bin/bash
# =============================================================================
#  stash/packaging/build.sh  —  Reynard's file manager
#
#  Built from the stash folder of the Reynard repo at the pinned commit. stash
#  is Reynard's copy of Omarchy's Folio, with its file-chooser portal backend
#  and FileManager1 service.
# =============================================================================
set -euo pipefail

# shellcheck source=/dev/null # lib.sh from reynard-linux/packages, which its runner passes in
source "${REYNARD_LIB:?}"

if [[ $MODE == "build" ]]; then
    rm -rf /root
    mkdir -p /root/
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

# 1 — Source and version
# =============================================================================
VERSION=$(< "$SRC/VERSION")
SNAPSHOT=$REYNARD_SNAPSHOT
ok "stash ${VERSION} (${SNAPSHOT})"

describe_rpm stash "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build cmake ninja-build gcc-c++ pkgconf-pkg-config \
    qt6-qtbase-devel qt6-qtbase-private-devel qt6-qtdeclarative-devel \
    glib2-devel fontconfig-devel wayland-devel zlib-ng-compat-devel libvterm-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building stash..."
cmake -S "$SRC" -B "$WORKDIR/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build "$WORKDIR/build"
STAGE="$WORKDIR/stage"
DESTDIR="$STAGE" cmake --install "$WORKDIR/build"
[[ -x "$STAGE/usr/bin/stash" ]] || die "stash was not installed"

# Every staged file, and the directories no installed package already owns.
FILES=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort)
DIRS=$(cd "$STAGE" && find . -mindepth 1 -type d | sed 's|^\.||' | sort \
    | while read -r d; do rpm -qf "$d" >/dev/null 2>&1 || echo "%dir $d"; done)

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/stash.spec" <<SPEC
%global debug_package %{nil}

Name:           stash
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reynard's file manager
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/stash
# QML modules and image plugins load at runtime, unseen by the ELF scan.
Requires:       qt6-qtdeclarative
Requires:       qt6-qtimageformats
Requires:       qt6-qtmultimedia
Requires:       qt6-qtsvg
Requires:       qt6-qtwayland
Requires:       libarchive
Requires:       xdg-utils
Requires:       hicolor-icon-theme
Recommends:     ffmpegthumbnailer
Recommends:     poppler-utils
Recommends:     acl
Recommends:     libsecret
Recommends:     gnupg2
Recommends:     mkisofs
Requires:       python3-aiohttp
Requires:       openssl
Requires:       gvfs-fuse
Requires:       gvfs-smb
Requires:       gvfs-nfs
Recommends:     jq

%description
stash is a keyboard-first file manager that follows the Reynard theme
and language, with a file-chooser portal backend. It is Reynard's copy of
Omarchy's Folio.

%install
cp -a "$STAGE/." %{buildroot}/

%files
${DIRS}
${FILES}

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/stash.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "stash-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
