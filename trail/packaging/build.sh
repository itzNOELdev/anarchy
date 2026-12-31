#!/bin/bash
# =============================================================================
#  trail/packaging/build.sh  —  the Reynard manual's app
#
#  Built from the trail folder of the Reynard repo at the pinned commit. The
#  manual itself comes with the desktop, in /usr/share/reynard/manual.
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
VERSION=$(sed -n 's/^const char version\[\] = "\(.*\)";$/\1/p' "$SRC/src/main.cpp")
[[ -n $VERSION ]] || die "no version in src/main.cpp"
SNAPSHOT=$REYNARD_SNAPSHOT
ok "trail ${VERSION} (${SNAPSHOT})"

describe_rpm trail "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
mapfile -t BUILD_REQUIRES < "$SRC/packaging/build-requires"
build_deps rpm-build "${BUILD_REQUIRES[@]}"
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building trail..."
cmake -S "$SRC" -B "$WORKDIR/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$WORKDIR/build" --parallel "$(nproc)" --target trail
STAGE="$WORKDIR/stage"
DESTDIR="$STAGE" cmake --install "$WORKDIR/build"
[[ -x "$STAGE/usr/bin/trail" ]] || die "trail was not installed"

# Every staged file, and the directories no installed package already owns.
FILES=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort)
DIRS=$(cd "$STAGE" && find . -mindepth 1 -type d | sed 's|^\.||' | sort \
    | while read -r d; do rpm -qf "$d" >/dev/null 2>&1 || echo "%dir $d"; done)

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/trail.spec" <<SPEC
%global debug_package %{nil}

Name:           trail
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reads and searches the Reynard manual
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/trail
# QML modules and image plugins load at runtime, unseen by the ELF scan.
$(sed 's/^/Requires:       /' "$SRC/packaging/requires")

%description
trail shows the Reynard manual in a window that follows the desktop's theme,
with search over every chapter.

%install
cp -a "$STAGE/." %{buildroot}/

%files
${DIRS}
${FILES}

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/trail.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "trail-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
