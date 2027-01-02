#!/bin/bash
# =============================================================================
#  reynard-cli/packaging/build.sh  —  Reynard's Rust CLI router
#
#  Built from the reynard-cli folder of the Reynard repo at the pinned commit.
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
[[ -n $VERSION ]] || die "Could not read reynard-cli's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "reynard-cli ${VERSION} (${SNAPSHOT})"

describe_rpm reynard-cli "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building reynard-cli..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --offline --manifest-path "$SRC/Cargo.toml"
[[ -x $CARGO_TARGET_DIR/release/reynard ]] || die "reynard was not built"

RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat >"$RPMBUILD/SPECS/reynard-cli.spec" <<SPEC
%global debug_package %{nil}

Name:           reynard-cli
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Fast CLI router and metadata registry for Reynard
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/reynard-cli

%description
Zero-dependency Rust CLI router for Reynard, installed as /usr/bin/reynard.
Scans # reynard:* command headers, resolves direct routes, aliases,
group/prefix help, JSON/Markdown listings, and metadata validation, and execs
target commands directly.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/reynard" %{buildroot}/usr/bin/reynard
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/reynard-cli/README.md

%files
/usr/bin/reynard
%doc /usr/share/doc/reynard-cli/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/reynard-cli.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "reynard-cli-*.rpm" | head -1)
[[ -f $RPM_FILE ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"