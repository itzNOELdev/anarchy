#!/bin/bash
# =============================================================================
#  forage/packaging/build.sh  —  Forage, Reynard's software catalog & runner
#
#  Built from the forage folder of the Reynard repo at the pinned commit.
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
[[ -n $VERSION ]] || die "Could not read forage's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "forage ${VERSION} (${SNAPSHOT})"

describe_rpm forage "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building forage..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x $CARGO_TARGET_DIR/release/forage ]] || die "forage was not built"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat >"$RPMBUILD/SPECS/forage.spec" <<SPEC
%global debug_package %{nil}

Name:           forage
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Optional software catalog and PTY progress runner for Reynard
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/forage
Requires:       util-linux

%description
Forage manages Reynard's optional software catalog (Flatpak, mise, Homebrew,
and custom installers), leftover data inspection/cleanup, and background PTY
install/remove notifications with live progress bars.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/forage" %{buildroot}/usr/bin/forage
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/forage/README.md

%files
/usr/bin/forage
%doc /usr/share/doc/forage/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/forage.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "forage-*.rpm" | head -1)
[[ -f $RPM_FILE ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"