#!/bin/bash
# =============================================================================
#  den/packaging/build.sh  —  Reynard's Settings app
#
#  Built from the den folder of the Reynard repo at the pinned commit. den is
#  Reynard's copy of ipkalid's Settings app for Omarchy.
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
VERSION=$(sed -n 's/^#define DEN_VERSION "\(.*\)"$/\1/p' "$SRC/src/version.h")
[[ -n $VERSION ]] || die "no DEN_VERSION in src/version.h"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "den ${VERSION} (${SNAPSHOT})"

describe_rpm den "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build make gcc-c++ qt6-qtbase-devel qt6-qtdeclarative-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building den..."
mkdir -p "$WORKDIR/build"
(cd "$WORKDIR/build" && qmake6 "$SRC/den.pro" && make -j"$(nproc)")
STAGE="$WORKDIR/stage"
install -Dm755 "$WORKDIR/build/den" "$STAGE/usr/bin/den"
install -Dm644 "$SRC/data/den.desktop" "$STAGE/usr/share/applications/den.desktop"
install -Dm644 "$SRC/data/den.svg" "$STAGE/usr/share/icons/hicolor/scalable/apps/den.svg"
install -Dm644 "$SRC/LICENSE" "$STAGE/usr/share/licenses/den/LICENSE"
install -Dm644 "$SRC/NOTICE" "$STAGE/usr/share/licenses/den/NOTICE"
install -Dm644 "$SRC/README.md" "$STAGE/usr/share/doc/den/README.md"
[[ -x "$STAGE/usr/bin/den" ]] || die "den was not installed"

# Every staged file, and the directories no installed package already owns.
FILES=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort)
DIRS=$(cd "$STAGE" && find . -mindepth 1 -type d | sed 's|^\.||' | sort \
    | while read -r d; do rpm -qf "$d" >/dev/null 2>&1 || echo "%dir $d"; done)

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/den.spec" <<SPEC
%global debug_package %{nil}

Name:           den
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reynard's Settings app
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/den
# QML modules and image plugins load at runtime, unseen by the ELF scan.
Requires:       qt6-qtdeclarative
Requires:       qt6-qtimageformats
Requires:       qt6-qtwayland
Requires:       hyprland
Requires:       squashfs-tools
Requires:       hicolor-icon-theme
Recommends:     NetworkManager
Recommends:     bluez
Recommends:     pulseaudio-utils
Recommends:     power-profiles-daemon
Recommends:     brightnessctl
Recommends:     jetbrainsmono-nerd-fonts

%description
den changes Wi-Fi, sound, displays, keyboard, appearance and the rest of
Reynard's settings without editing config files. It is Reynard's copy of
ipkalid's Settings app for Omarchy.

%install
cp -a "$STAGE/." %{buildroot}/

%files
${DIRS}
${FILES}

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/den.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "den-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
