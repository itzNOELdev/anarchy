#!/bin/bash
# =============================================================================
#  kiln/packaging/build.sh  —  Kiln, Reynard's local system image builder
#
#  Built from the kiln folder of the Reynard repo at the pinned commit.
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
[[ -n $VERSION ]] || die "Could not read kiln's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "kiln ${VERSION} (${SNAPSHOT})"

describe_rpm kiln "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building kiln..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x $CARGO_TARGET_DIR/release/kiln ]] || die "kiln was not built"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat >"$RPMBUILD/SPECS/kiln.spec" <<SPEC
%global debug_package %{nil}

Name:           kiln
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Local system image builder and checkout manager for Reynard
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/kiln
Requires:       acl
Requires:       bootc
Requires:       curl
Requires:       dnf5
Requires:       git-core
Requires:       ostree
Requires:       podman
Requires:       skopeo

%description
Kiln manages Reynard's per-account desktop overrides, safe image package lists,
channels (Stable, Latest, Dev), custom Containerfiles, isolated Podman builds,
validation, and bootc staging.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/kiln" %{buildroot}/usr/bin/kiln
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/kiln/README.md

%files
/usr/bin/kiln
%doc /usr/share/doc/kiln/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/kiln.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "kiln-*.rpm" | head -1)
[[ -f $RPM_FILE ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
