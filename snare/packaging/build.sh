#!/bin/bash
# =============================================================================
#  snare/packaging/build.sh  —  Reynard's screenshot, annotation and text recognition tool
#
#  Built from the snare folder of the Reynard repo at the pinned commit. snare
#  is Reynard's copy of omasnap; its text recognition needs Tesseract's English
#  data at runtime.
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
ok "snare ${VERSION} (${SNAPSHOT})"

describe_rpm snare "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build cmake ninja-build gcc-c++ pkgconf-pkg-config \
    qt6-qtbase-devel qt6-qtbase-private-devel layer-shell-qt-devel \
    wayland-devel wayland-protocols-devel libdeflate-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building snare..."
cmake -S "$SRC" -B "$WORKDIR/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_TESTING=OFF
cmake --build "$WORKDIR/build"
STAGE="$WORKDIR/stage"
DESTDIR="$STAGE" cmake --install "$WORKDIR/build"
install -Dm644 "$SRC/LICENSE" "$STAGE/usr/share/licenses/snare/LICENSE"
install -Dm644 "$SRC/NOTICE" "$STAGE/usr/share/licenses/snare/NOTICE"
install -Dm644 "$SRC/README.md" "$STAGE/usr/share/doc/snare/README.md"
[[ -x "$STAGE/usr/bin/snare" ]] || die "snare was not installed"

# Every staged file, and the directories no installed package already owns.
FILES=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort)
DIRS=$(cd "$STAGE" && find . -mindepth 1 -type d | sed 's|^\.||' | sort \
    | while read -r d; do rpm -qf "$d" >/dev/null 2>&1 || echo "%dir $d"; done)

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/snare.spec" <<SPEC
%global debug_package %{nil}

Name:           snare
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Screenshots, annotation and text recognition for Reynard
License:        GPL-3.0-only AND MIT AND OFL-1.1 AND ISC
URL:            https://github.com/reynard-linux/reynard/tree/main/snare
Requires:       tesseract
Requires:       tesseract-langpack-eng
Requires:       wl-clipboard
Requires:       xdg-utils

%description
snare captures a region, window or screen on Hyprland, annotates it and
recognises its text. It is Reynard's copy of omasnap.

%install
cp -a "$STAGE/." %{buildroot}/

%files
${DIRS}
${FILES}

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/snare.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "snare-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
