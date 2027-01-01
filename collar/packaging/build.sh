#!/bin/bash
# =============================================================================
#  collar/packaging/build.sh  —  Reynard's titlebar plugin for Hyprland
#
#  Built from the collar folder of the Reynard repo at the pinned commit. A
#  Hyprland plugin loads only into the exact Hyprland it was compiled against,
#  so collar is built against the hyprland-devel of the COPR that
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

# 1 — Version: collar's VERSION file, the pinned commit, and the exact
#     Hyprland build it is compiled against
# =============================================================================
info "Enabling the Hyprland COPR..."
dnf install -y dnf5-plugins --setopt=install_weak_deps=False -q
dnf copr enable -y lionheartp/Hyprland

COLLAR_VERSION=$(< "$SRC/VERSION")
HYPRLAND_EVR=$(dnf repoquery -q --latest-limit=1 --arch x86_64 --qf '%{version}-%{release}\n' hyprland | tail -1)
[[ -n "$HYPRLAND_EVR" ]] || die "Could not resolve hyprland in the COPR"
HYPRLAND_VR="${HYPRLAND_EVR%"$NVR_DIST"}"
COLLAR_INFO="hypr${HYPRLAND_VR//-/_}.${REYNARD_SNAPSHOT}"
ok "collar ${COLLAR_VERSION} (${COLLAR_INFO}) for hyprland ${HYPRLAND_EVR}"

# 2 — Build dependencies
# =============================================================================
build_deps rpm-build cmake gcc-c++ pkgconf-pkg-config \
    "hyprland-devel = ${HYPRLAND_EVR}" hyprgraphics-devel \
    libdrm-devel libinput-devel systemd-devel pixman-devel \
    wayland-devel libxkbcommon-devel
describe_rpm collar "$COLLAR_VERSION" "$NVR_ARCH" "$COLLAR_INFO"
describe_done
COLLAR_RELEASE=$(mink_release "$COLLAR_INFO")

# 3 — Build
# =============================================================================
info "Building collar..."
cmake -S "$SRC" -B "$WORKDIR/collar-build" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$WORKDIR/collar-build" -j"$(nproc)"
DESTDIR="$WORKDIR/collar-stage" cmake --install "$WORKDIR/collar-build"
[[ -f "$WORKDIR/collar-stage/usr/lib64/collar/collar.so" ]] || die "collar.so was not installed"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/collar.spec" <<SPEC
%global debug_package %{nil}

Name:           collar
Version:        ${COLLAR_VERSION}
Release:        ${COLLAR_RELEASE}%{?dist}
Summary:        Titlebars for floating windows in Reynard's Hyprland
License:        GPL-3.0-only AND BSD-3-Clause AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/collar
Requires:       hyprland = ${HYPRLAND_EVR}

%description
collar is the Hyprland plugin that draws titlebars on Reynard's floating
windows. It is Reynard's copy of omarchy-hyprland-titlebars, and loads only
into the Hyprland build it was compiled against.

%install
install -Dm755 "$WORKDIR/collar-stage/usr/lib64/collar/collar.so" %{buildroot}/usr/lib64/collar/collar.so
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/collar/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/collar/NOTICE

%files
%dir /usr/lib64/collar
/usr/lib64/collar/collar.so
%license /usr/share/licenses/collar/LICENSE
%license /usr/share/licenses/collar/NOTICE

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${COLLAR_VERSION}-${COLLAR_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/collar.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "collar-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "collar RPM not found after build"
cp "$RPM_FILE" /output/
rpm -qp --requires "$RPM_FILE"

ok "collar RPM ready"
