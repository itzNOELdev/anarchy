#!/bin/bash
# =============================================================================
#  kit/packaging/build.sh  —  tiny mode's background, launcher and status bar
#
#  Builds kit-background, kit-launcher and kit-status from the kit folder of
#  the Reynard repo at the pinned commit, one RPM each. They are Reynard's
#  copies of omarchy-tiny-background, -launcher and -status.
# =============================================================================
set -euo pipefail

# shellcheck source=/dev/null # lib.sh from reynard-linux/packages, which its runner passes in
source "${REYNARD_LIB:?}"

PROGRAMS=(background launcher status)

if [[ $MODE == "build" ]]; then
    rm -rf /root
    mkdir -p /root/
fi

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT

# 1 — Source and versions
# =============================================================================
SNAPSHOT=$REYNARD_SNAPSHOT

declare -A VERSION
for program in "${PROGRAMS[@]}"; do
    VERSION[$program]=$(< "$SRC/$program/VERSION")
    ok "kit-$program ${VERSION[$program]} (${SNAPSHOT})"
    describe_rpm "kit-$program" "${VERSION[$program]}" "$NVR_ARCH" "$SNAPSHOT"
done
# 2 — Build and package each program
# =============================================================================
info "Installing build dependencies..."
build_deps \
    rpm-build make gcc pkgconf-pkg-config \
    wayland-devel wayland-protocols-devel pixman-devel freetype-devel libxkbcommon-devel
describe_done
FULL_RELEASE=$(mink_release "$SNAPSHOT")

declare -A SUMMARY=(
    [background]="Solid-colour background for Reynard's tiny mode"
    [launcher]="Application launcher for Reynard's tiny mode"
    [status]="Status bar for Reynard's tiny mode"
)
# The launcher and the status bar draw text in JetBrains Mono Nerd Font.
declare -A REQUIRES=(
    [background]=""
    [launcher]="Requires:       jetbrainsmono-nerd-fonts"
    [status]="Requires:       jetbrainsmono-nerd-fonts"
)

for program in "${PROGRAMS[@]}"; do
    name="kit-$program"
    src="$SRC/$program"
    info "[$name] Building..."
    make -C "$src"
    [[ -x "$src/$name" ]] || die "[$name] was not built"

    RPMBUILD="$WORKDIR/rpmbuild-$program"
    mkdir -p "$RPMBUILD"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
    cat > "$RPMBUILD/SPECS/$name.spec" <<SPEC
%global debug_package %{nil}

Name:           ${name}
Version:        ${VERSION[$program]}
Release:        ${FULL_RELEASE}%{?dist}
Summary:        ${SUMMARY[$program]}
License:        GPL-3.0-only AND MIT
URL:            https://github.com/reynard-linux/reynard/tree/main/kit/${program}
${REQUIRES[$program]}

%description
${name} is part of tiny mode, Reynard's minimal desktop for low-memory
machines. It is Reynard's copy of omarchy-tiny-${program}.

%install
install -Dm755 "$src/$name" %{buildroot}/usr/bin/${name}
install -Dm644 "$src/LICENSE" %{buildroot}/usr/share/licenses/${name}/LICENSE
install -Dm644 "$src/NOTICE" %{buildroot}/usr/share/licenses/${name}/NOTICE

%files
/usr/bin/${name}
%license /usr/share/licenses/${name}/LICENSE
%license /usr/share/licenses/${name}/NOTICE

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION[$program]}-${FULL_RELEASE}
- Automated build
SPEC

    rpmbuild --define "_topdir $RPMBUILD" -bb "$RPMBUILD/SPECS/$name.spec" 2>&1
    RPM_FILE=$(find "$RPMBUILD/RPMS" -name "$name-*.rpm" | head -1)
    [[ -f "$RPM_FILE" ]] || die "[$name] RPM not found after build"
    cp "$RPM_FILE" /output/
    ok "[$name] RPM ready: /output/$(basename "$RPM_FILE")"
done
