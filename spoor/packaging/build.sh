#!/bin/bash
# =============================================================================
#  spoor/packaging/build.sh  —  Spoor, Reynard's session save/restore engine
#
#  Built from the spoor folder of the Reynard repo at the pinned commit.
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
[[ -n $VERSION ]] || die "Could not read spoor's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "spoor ${VERSION} (${SNAPSHOT})"

describe_rpm spoor "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building spoor..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x $CARGO_TARGET_DIR/release/spoor ]] || die "spoor was not built"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat >"$RPMBUILD/SPECS/spoor.spec" <<SPEC
%global debug_package %{nil}

Name:           spoor
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Session save and restore engine for Hyprland and Reynard
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/spoor
Requires:       util-linux

%description
Spoor saves and restores Hyprland sessions: matching windows to desktop
entries, inspecting terminals and tabs, resuming agent conversations, safely
preparing browser session restore, and guarding command replay.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/spoor" %{buildroot}/usr/bin/spoor
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/spoor/README.md

%files
/usr/bin/spoor
%doc /usr/share/doc/spoor/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/spoor.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "spoor-*.rpm" | head -1)
[[ -f $RPM_FILE ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
