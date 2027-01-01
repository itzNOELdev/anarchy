#!/bin/bash
# =============================================================================
#  roam/packaging/build.sh  —  Reynard's camera plugin for Hyprland
#
#  Built from the roam folder of the Reynard repo at the pinned commit. A
#  Hyprland plugin loads only into the exact Hyprland it was compiled against,
#  so roam is built against the hyprland-devel of the COPR that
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

# 1 — Version: roam's VERSION file, the pinned commit, and the exact
#     Hyprland build it is compiled against
# =============================================================================
info "Enabling the Hyprland COPR..."
dnf install -y dnf5-plugins --setopt=install_weak_deps=False -q
dnf copr enable -y lionheartp/Hyprland

ROAM_VERSION=$(< "$SRC/VERSION")
HYPRLAND_EVR=$(dnf repoquery -q --latest-limit=1 --arch x86_64 --qf '%{version}-%{release}\n' hyprland | tail -1)
[[ -n "$HYPRLAND_EVR" ]] || die "Could not resolve hyprland in the COPR"
HYPRLAND_VR="${HYPRLAND_EVR%"$NVR_DIST"}"
ROAM_INFO="hypr${HYPRLAND_VR//-/_}.${REYNARD_SNAPSHOT}"
ok "roam ${ROAM_VERSION} (${ROAM_INFO}) for hyprland ${HYPRLAND_EVR}"

# 2 — Build dependencies
# =============================================================================
build_deps rpm-build cmake gcc-c++ pkgconf-pkg-config \
    "hyprland-devel = ${HYPRLAND_EVR}" hyprgraphics-devel \
    hyprcursor-devel cairo-devel librsvg2-devel libXcursor-devel \
    libdrm-devel libinput-devel systemd-devel pixman-devel \
    wayland-devel libxkbcommon-devel
describe_rpm roam "$ROAM_VERSION" "$NVR_ARCH" "$ROAM_INFO"
describe_done
ROAM_RELEASE=$(mink_release "$ROAM_INFO")

# 3 — Build
# =============================================================================
info "Building roam..."
cmake -S "$SRC" -B "$WORKDIR/roam-build" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$WORKDIR/roam-build" -j"$(nproc)"
DESTDIR="$WORKDIR/roam-stage" cmake --install "$WORKDIR/roam-build"
[[ -f "$WORKDIR/roam-stage/usr/lib64/roam/roam.so" ]] || die "roam.so was not installed"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/roam.spec" <<SPEC
%global debug_package %{nil}

Name:           roam
Version:        ${ROAM_VERSION}
Release:        ${ROAM_RELEASE}%{?dist}
Summary:        A camera over Reynard's endless layouts
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/roam
Requires:       hyprland = ${HYPRLAND_EVR}

%description
roam is the Hyprland plugin that zooms the endless layouts Atlas and Canvas out
and moves over them from the touchpad, the mouse and the keyboard. It loads only
into the Hyprland build it was compiled against.

%install
install -Dm755 "$WORKDIR/roam-stage/usr/lib64/roam/roam.so" %{buildroot}/usr/lib64/roam/roam.so
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/roam/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/roam/NOTICE

%files
%dir /usr/lib64/roam
/usr/lib64/roam/roam.so
%license /usr/share/licenses/roam/LICENSE
%license /usr/share/licenses/roam/NOTICE

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${ROAM_VERSION}-${ROAM_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/roam.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "roam-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "roam RPM not found after build"
cp "$RPM_FILE" /output/
rpm -qp --requires "$RPM_FILE"

ok "roam RPM ready"
