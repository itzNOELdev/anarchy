#!/bin/bash
# =============================================================================
#  albino/packaging/build.sh  —  Reynard's theme maker
#
#  Built from the albino folder of the Reynard repo at the pinned commit.
#  albino is Reynard's copy of Omarchy's Aether: a Wails app, so a Go binary
#  with its Svelte frontend embedded. The image updates it; it has no updater
#  of its own. Its two shell plugins ship under /usr/share/albino, and
#  albino-install-reynard-plugins adds them to a user's shell.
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
VERSION=$(< "$SRC/VERSION")
SNAPSHOT=$REYNARD_SNAPSHOT
ok "albino ${VERSION} (${SNAPSHOT})"

describe_rpm albino "$VERSION" "$NVR_ARCH" "$SNAPSHOT"

# 2 — Build
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build golang gcc pkgconf-pkg-config nodejs-npm \
    gtk4-devel webkitgtk6.0-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

info "Building albino..."
# The version the frontend shows, as upstream's release CI stamps it.
(cd "$SRC/frontend" && npm version "$VERSION" --no-git-tag-version --allow-same-version >/dev/null \
    && npm ci --no-audit --no-fund && npm run build)
# What `make build` runs, with the bindings as committed.
(cd "$SRC" && CGO_ENABLED=1 go build -trimpath -buildmode=pie \
    -tags production \
    -ldflags "-s -w -X albino/cli.Version=${VERSION}" \
    -o "$WORKDIR/albino" .)
STAGE="$WORKDIR/stage"
install -Dm755 "$WORKDIR/albino" "$STAGE/usr/bin/albino"
install -Dm644 "$SRC/org.reynard.albino.desktop" "$STAGE/usr/share/applications/org.reynard.albino.desktop"
install -Dm644 "$SRC/org.reynard.albino.url-handler.desktop" "$STAGE/usr/share/applications/org.reynard.albino.url-handler.desktop"
install -Dm644 "$SRC/assets/albino-icon-512.png" "$STAGE/usr/share/icons/hicolor/512x512/apps/albino.png"
install -d "$STAGE/usr/share/albino/reynard-plugins"
cp -a "$SRC/contrib/quickshell/wallpapers" "$SRC/contrib/quickshell/blueprints" "$STAGE/usr/share/albino/reynard-plugins/"
install -Dm755 "$SRC/contrib/quickshell/install.sh" "$STAGE/usr/bin/albino-install-reynard-plugins"
install -Dm644 "$SRC/LICENSE" "$STAGE/usr/share/licenses/albino/LICENSE"
install -Dm644 "$SRC/NOTICE" "$STAGE/usr/share/licenses/albino/NOTICE"
install -Dm644 "$SRC/README.md" "$STAGE/usr/share/doc/albino/README.md"
[[ -x "$STAGE/usr/bin/albino" ]] || die "albino was not installed"

# Every staged file, and the directories no installed package already owns.
FILES=$(cd "$STAGE" && find . \( -type f -o -type l \) | sed 's|^\.||' | sort)
DIRS=$(cd "$STAGE" && find . -mindepth 1 -type d | sed 's|^\.||' | sort \
    | while read -r d; do rpm -qf "$d" >/dev/null 2>&1 || echo "%dir $d"; done)

# 3 — RPM
# =============================================================================
RPMBUILD="$WORKDIR/rpmbuild"
mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
cat > "$RPMBUILD/SPECS/albino.spec" <<SPEC
%global debug_package %{nil}

Name:           albino
Version:        ${VERSION}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        Reynard's theme maker
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/albino
Requires:       hicolor-icon-theme
Requires:       xdg-utils

%description
albino makes Reynard themes: it pulls a palette from a wallpaper, lets
you adjust every color and writes a complete theme. It is Reynard's copy
of Omarchy's Aether.

%install
cp -a "$STAGE/." %{buildroot}/

%files
${DIRS}
${FILES}

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${FULL_RELEASE}
- Automated build
SPEC

rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/albino.spec" 2>&1
RPM_FILE=$(find "$RPMBUILD/RPMS" -name "albino-*.rpm" | head -1)
[[ -f "$RPM_FILE" ]] || die "RPM not found after build"
cp "$RPM_FILE" /output/
ok "RPM ready: /output/$(basename "$RPM_FILE")"
rpm -qp --list "$RPM_FILE"
