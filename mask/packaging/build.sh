#!/bin/bash
# =============================================================================
#  mask/packaging/build.sh  —  Face Unlock's helper, scanner and PAM module
#
#  Built from the mask folder of the Reynard repo at the pinned commit, with
#  the models it runs, which are fetched here and checked against their sums.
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
[[ -n "$VERSION" ]] || die "Could not read mask's version from Cargo.toml"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "mask ${VERSION} (${SNAPSHOT})"

describe_rpm mask "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps rpm-build cargo rust gcc pkgconf-pkg-config systemd-rpm-macros curl
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building mask..."
export CARGO_HOME="$WORKDIR/cargo-home" CARGO_TARGET_DIR="$WORKDIR/target"
cargo build --release --locked --workspace --manifest-path "$SRC/Cargo.toml"
[[ -x "$CARGO_TARGET_DIR/release/mask" && -f "$CARGO_TARGET_DIR/release/libpam_mask.so" ]] || die "mask was not built"

info "Fetching the models..."
MODELS="$WORKDIR/models"
mkdir -p "$MODELS"
while read -r url; do
    curl -fsSL --proto '=https' --retry 3 -o "$MODELS/${url##*/}" "$url"
done < "$SRC/data/models/URLS"
(cd "$MODELS" && sha256sum --strict -c "$SRC/data/models/SHA256SUMS") || die "a model is not the one it should be"

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/mask.spec" <<SPEC
%global debug_package %{nil}

Name:           mask
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Face Unlock for the Reynard desktop
License:        GPL-3.0-only AND MIT AND Apache-2.0
URL:            https://github.com/reynard-linux/reynard/tree/main/mask
BuildRequires:  systemd-rpm-macros
Requires:       onnxruntime
Requires:       pam
Requires:       systemd
Requires:       systemd-udev

%description
Unlocks the Reynard desktop when it sees its owner's face. This is the helper
that keeps the faces and decides, the scanner that reads the camera and runs
the models, and the PAM module for sudo, prompts and the login. It does nothing
until it is set up with \`reynard security face setup\`.

%install
install -Dm755 "$CARGO_TARGET_DIR/release/mask" %{buildroot}/usr/libexec/mask
install -Dm755 "$CARGO_TARGET_DIR/release/libpam_mask.so" %{buildroot}/usr/lib64/security/pam_mask.so
install -Dm644 -t %{buildroot}/usr/share/mask/models "$MODELS"/*.onnx
install -Dm644 -t %{buildroot}/usr/lib/systemd/system "$SRC"/data/systemd/*
install -Dm644 "$SRC/data/sysusers.conf" %{buildroot}/usr/lib/sysusers.d/reynard-mask.conf
install -Dm644 "$SRC/data/reynard-mask-password" %{buildroot}/etc/pam.d/reynard-mask-password
install -Dm644 -t %{buildroot}/usr/share/licenses/mask "$SRC/LICENSE" "$SRC/NOTICE"
install -Dm644 -t %{buildroot}/usr/share/licenses/mask/models "$SRC"/data/models/{SOURCES,YUNET-LICENSE,APACHE-2.0}
install -Dm644 "$SRC/README.md" %{buildroot}/usr/share/doc/mask/README.md

%files
/usr/libexec/mask
/usr/lib64/security/pam_mask.so
/usr/share/mask
/usr/lib/systemd/system/reynard-mask*
/usr/lib/sysusers.d/reynard-mask.conf
%config /etc/pam.d/reynard-mask-password
%license /usr/share/licenses/mask
%doc /usr/share/doc/mask/README.md

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/mask.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "mask-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
