#!/bin/bash
# =============================================================================
#  lure/packaging/build.sh  —  the screen-share picker
#
#  The picker xdg-desktop-portal-hyprland opens in Reynard, showing a preview
#  of each window and monitor. Built from the lure folder of the Reynard repo
#  at the pinned commit; lure is Reynard's copy of hyprland-preview-share-picker
#  and replaces that package where it is installed.
# =============================================================================
set -euo pipefail

# shellcheck source=/dev/null # lib.sh from reynard-linux/packages, which its runner passes in
source "${REYNARD_LIB:?}"

NAME=lure

if [[ $MODE == "build" ]]; then
    rm -rf /root
    mkdir -p /root/
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

# 1 — Version and build dependencies
# =============================================================================
VERSION=$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$SRC/Cargo.toml" | head -1)
[[ -n "$VERSION" ]] || die "Could not read lure's version from Cargo.toml"
ok "lure ${VERSION} (${REYNARD_SNAPSHOT})"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc pkgconf-pkg-config \
    gtk4-devel gtk4-layer-shell-devel wayland-devel
describe_rpm "$NAME" "$VERSION" "$NVR_ARCH" "$REYNARD_SNAPSHOT"
describe_done
RELEASE=$(mink_release "$REYNARD_SNAPSHOT")

# 2 — Build
# =============================================================================
info "Building..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
BINARY="$CARGO_TARGET_DIR/release/$NAME"
[[ -x "$BINARY" ]] || die "$NAME was not built"
"$BINARY" schema > "$WORKDIR/schema.json"

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/$NAME.spec" <<SPEC
%global debug_package %{nil}

Name:           ${NAME}
Version:        ${VERSION}
Release:        ${RELEASE}%{?dist}
Summary:        Screen-share picker with window previews for Hyprland
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/lure
Requires:       xdg-desktop-portal-hyprland
# Its name before Reynard renamed it; no other release of that name follows.
Obsoletes:      hyprland-preview-share-picker <= ${VERSION}

%description
A picker for xdg-desktop-portal-hyprland that shows a live preview of every
window and monitor offered for screen sharing.

%install
install -Dm755 "${BINARY}" %{buildroot}/usr/bin/${NAME}
install -Dm644 "$WORKDIR/schema.json" %{buildroot}/usr/share/${NAME}/schema.json
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/${NAME}/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/${NAME}/NOTICE

%files
/usr/bin/${NAME}
%dir /usr/share/${NAME}
/usr/share/${NAME}/schema.json
%license /usr/share/licenses/${NAME}/LICENSE
%license /usr/share/licenses/${NAME}/NOTICE

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/$NAME.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "$NAME-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
