#!/bin/bash
# =============================================================================
#  backstage/packaging/build.sh  —  Backstage, what every app may use
#
#  Built from the backstage folder of the Reynard repo at the pinned commit: the
#  helper that slows and pauses the apps nobody can see, run by
#  reynard-backstage.service.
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
VERSION=$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$SRC/Cargo.toml" | head -1)
[[ -n "$VERSION" ]] || die "Could not read backstage's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "backstage ${VERSION} (${SNAPSHOT})"

describe_rpm backstage "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building backstage..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x "$CARGO_TARGET_DIR/release/backstage" ]] || die "backstage was not built"

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/backstage.spec" <<SPEC
%global debug_package %{nil}

Name:           backstage
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        The helper that slows and pauses hidden apps
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/backstage
Requires:       hyprland
Requires:       iproute
Requires:       pipewire-utils
Requires:       pulseaudio-utils
Requires:       systemd-libs

%description
Backstage decides what every app on the Reynard desktop may use. The apps nobody
can see are slowed down or paused, and are back the moment they are looked at,
and any app can have cores and limits of its own.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/backstage" %{buildroot}/usr/bin/backstage
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/backstage/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/backstage/NOTICE
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/backstage/README.md

%files
/usr/bin/backstage
%license /usr/share/licenses/backstage/LICENSE
%license /usr/share/licenses/backstage/NOTICE
%doc /usr/share/doc/backstage/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/backstage.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "backstage-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
