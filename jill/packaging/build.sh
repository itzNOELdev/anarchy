#!/bin/bash
# =============================================================================
#  jill/packaging/build.sh  —  Jill, Reynard's assistant
#
#  Built from the jill folder of the Reynard repo at the pinned commit: the
#  helper behind her card in the shell, which `reynard toggle jill` turns on.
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
[[ -n "$VERSION" ]] || die "Could not read jill's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "jill ${VERSION} (${SNAPSHOT})"

describe_rpm jill "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc pkgconf-pkg-config sqlite-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building jill..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --manifest-path "$SRC/Cargo.toml"
[[ -x "$CARGO_TARGET_DIR/release/jill" ]] || die "jill was not built"

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/jill.spec" <<SPEC
%global debug_package %{nil}

Name:           jill
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reynard's assistant
License:        GPL-3.0-only
URL:            https://github.com/reynard-linux/reynard/tree/main/jill
Requires:       bubblewrap
Requires:       glib2
Requires:       grim
Requires:       hyprland
Requires:       onnxruntime
Requires:       pipewire
Requires:       pipewire-utils
Requires:       tesseract
Requires:       tesseract-langpack-eng
Requires:       voxtype
Requires:       wtype
Requires:       xdg-utils

%description
Jill is the assistant of the Reynard desktop. This is her helper: it runs what
she wants to do, asks the user first through her card in the shell, keeps what
undoing needs, and holds what she remembers. She thinks with the coding agent
the user already has, such as Claude Code.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/jill" %{buildroot}/usr/bin/jill
install -Dm644 "$SRC/LICENSE" %{buildroot}/usr/share/licenses/jill/LICENSE
install -Dm644 "$SRC/NOTICE" %{buildroot}/usr/share/licenses/jill/NOTICE
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/jill/README.md

%files
/usr/bin/jill
%license /usr/share/licenses/jill/LICENSE
%license /usr/share/licenses/jill/NOTICE
%doc /usr/share/doc/jill/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/jill.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "jill-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
