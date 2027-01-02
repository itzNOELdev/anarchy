#!/bin/bash
# =============================================================================
#  tether/packaging/build.sh  —  Tether, native D-Bus network & Bluetooth CLI
#
#  Built from the tether folder of the Reynard repo at the pinned commit.
# =============================================================================
set -euo pipefail

# shellcheck source=/dev/null # lib.sh from reynard-linux/packages or packaging/runner
source "${REYNARD_LIB:?}"

if [[ $MODE == "build" ]]; then
  rm -rf /root
  mkdir -p /root/
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

VERSION=$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$SRC/Cargo.toml" | head -1)
[[ -n $VERSION ]] || die "Could not read tether's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "tether ${VERSION} (${SNAPSHOT})"

describe_rpm tether "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building tether..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x $CARGO_TARGET_DIR/release/tether ]] || die "tether was not built"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat >"$RPMBUILD/SPECS/tether.spec" <<SPEC
%global debug_package %{nil}

Name:           tether
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Native D-Bus Wi-Fi, Ethernet, captive DNS, and Bluetooth CLI
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/tether
Requires:       NetworkManager
Requires:       bluez
Requires:       systemd-resolved

%description
Tether manages Wi-Fi, Ethernet, captive-portal DNS fallback, and Bluetooth
directly over D-Bus (NetworkManager, BlueZ, systemd-resolved, systemd) and
kernel rfkill.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/tether" %{buildroot}/usr/bin/tether
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/tether/README.md

%files
/usr/bin/tether
%doc /usr/share/doc/tether/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/tether.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "tether-*.rpm" | head -1)
[[ -f $RPM_FILE ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
