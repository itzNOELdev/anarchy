#!/bin/bash
# =============================================================================
#  perk/packaging/build.sh  —  Reynard's cursor plugin for Hyprland
#
#  Built from the perk folder of the Reynard repo at the pinned commit. A
#  Hyprland plugin loads only into the exact Hyprland it was compiled against,
#  so perk is built against the hyprland-devel of the COPR that
#  reynard-linux/packages republishes Hyprland from, requires that exact build,
#  and is rebuilt whenever it moves (the linked hyprland-devel changes).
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

# 1 — Version: perk's VERSION file, the pinned commit, and the exact
#     Hyprland build it is compiled against
# =============================================================================
info "Enabling the Hyprland COPR..."
dnf install -y dnf5-plugins --setopt=install_weak_deps=False -q
dnf copr enable -y lionheartp/Hyprland

PERK_VERSION=$(< "$SRC/VERSION")
HYPRLAND_EVR=$(dnf repoquery -q --latest-limit=1 --arch x86_64 --qf '%{version}-%{release}\n' hyprland | tail -1)
[[ -n "$HYPRLAND_EVR" ]] || die "Could not resolve hyprland in the COPR"
HYPRLAND_VR="${HYPRLAND_EVR%"$NVR_DIST"}"
PERK_INFO="hypr${HYPRLAND_VR//-/_}.${REYNARD_SNAPSHOT}"
ok "perk ${PERK_VERSION} (${PERK_INFO}) for hyprland ${HYPRLAND_EVR}"

# 2 — Build dependencies
# =============================================================================
build_deps rpm-build cmake gcc-c++ pkgconf-pkg-config \
    "hyprland-devel = ${HYPRLAND_EVR}" hyprgraphics-devel \
    hyprcursor-devel cairo-devel librsvg2-devel libXcursor-devel \
    libdrm-devel libinput-devel systemd-devel pixman-devel \
    wayland-devel libxkbcommon-devel
describe_rpm perk "$PERK_VERSION" "$NVR_ARCH" "$PERK_INFO"
describe_done
PERK_RELEASE=$(mink_release "$PERK_INFO")

# 3 — Build
# =============================================================================
info "Building perk..."
cmake -S "$SRC" -B "$WORKDIR/perk-build" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$WORKDIR/perk-build" -j"$(nproc)"
DESTDIR="$WORKDIR/perk-stage" cmake --install "$WORKDIR/perk-build"
[[ -f "$WORKDIR/perk-stage/usr/lib64/perk/perk.so" ]] || die "perk.so was not installed"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/perk.spec" <<SPEC
%global debug_package %{nil}

Name:           perk
Version:        ${PERK_VERSION}
Release:        ${PERK_RELEASE}%{?dist}
Summary:        Shake to find the cursor in Reynard's Hyprland
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/perk
Requires:       hyprland = ${HYPRLAND_EVR}

%description
perk is the Hyprland plugin that enlarges the cursor while the mouse is shaken,
and can have it lean as it moves. It loads only into the Hyprland build it was
compiled against.

%install
install -Dm755 "$WORKDIR/perk-stage/usr/lib64/perk/perk.so" %{buildroot}/usr/lib64/perk/perk.so
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/perk/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/perk/NOTICE

%files
%dir /usr/lib64/perk
/usr/lib64/perk/perk.so
%license /usr/share/licenses/perk/LICENSE
%license /usr/share/licenses/perk/NOTICE

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${PERK_VERSION}-${PERK_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/perk.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "perk-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "perk RPM not found after build"
cp "$RPM_FILE" /output/
rpm -qp --requires "$RPM_FILE"

ok "perk RPM ready"
