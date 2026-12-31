#!/bin/bash
# =============================================================================
#  moult/packaging/build.sh  —  moult and moult-qt5
#
#  The Qt platform theme that colours Qt apps on Reynard, built from the moult
#  folder of the Reynard repo at the pinned commit: moult for Qt 6 and moult-qt5
#  for Qt 5, each into Fedora's plugin directory for its Qt. It uses Qt's
#  private headers, so it is rebuilt whenever the linked Qt moves.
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

VERSION=$(< "$SRC/VERSION")

# 1 — Build dependencies
# =============================================================================
build_deps rpm-build cmake gcc-c++ extra-cmake-modules \
    qt6-qtbase-devel qt6-qtbase-private-devel qt6-qtdeclarative-devel \
    kf6-kcolorscheme-devel kf6-kconfig-devel kf6-kiconthemes-devel \
    qt5-qtbase-devel qt5-qtbase-private-devel qt5-qtbase-static qt5-qtquickcontrols2-devel \
    kf5-kconfig-devel kf5-kconfigwidgets-devel kf5-kiconthemes-devel
describe_rpm moult "$VERSION" "$NVR_ARCH" "$REYNARD_SNAPSHOT"
describe_rpm moult-qt5 "$VERSION" "$NVR_ARCH" "$REYNARD_SNAPSHOT"
describe_done
RELEASE=$(mink_release "$REYNARD_SNAPSHOT")

# 2 — Build both, requiring Qt Quick Controls (the theme.quickStyle option),
#     which CMake otherwise drops silently when the module is missing
# =============================================================================
for qt in 6 5; do
    info "Building for Qt ${qt}..."
    cmake -S "$SRC" -B "$WORKDIR/build-qt$qt" \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_SKIP_INSTALL_RPATH=ON \
        "-DCMAKE_REQUIRE_FIND_PACKAGE_Qt${qt}QuickControls2=ON" \
        "-DBUILD_QT$((11 - qt))=OFF" \
        "-DQT${qt}_PLUGINDIR=lib64/qt${qt}/plugins"
    cmake --build "$WORKDIR/build-qt$qt" -j"$(nproc)"
    DESTDIR="$WORKDIR/stage-qt$qt" cmake --install "$WORKDIR/build-qt$qt"
done

# 3 — One RPM each
# =============================================================================
build_rpm() {
    local name=$1 qt=$2 replaces=$3
    local stage="$WORKDIR/stage-qt$qt" rpmbuild="$WORKDIR/rpmbuild-$name" rpm_file
    install -Dm644 "$SRC/LICENSE" "$stage/usr/share/licenses/$name/LICENSE"
    install -Dm644 "$SRC/NOTICE" "$stage/usr/share/licenses/$name/NOTICE"
    mkdir -p "$rpmbuild"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}
    cat > "$rpmbuild/SPECS/$name.spec" <<SPEC
%global debug_package %{nil}

Name:           ${name}
Version:        ${VERSION}
Release:        ${RELEASE}%{?dist}
Summary:        Reynard's Qt ${qt} platform theme, coloured by KDE colour schemes
License:        GPL-3.0-only AND BSD-2-Clause
URL:            https://github.com/reynard-linux/reynard/tree/main/moult
Provides:       ${replaces} = %{version}
Obsoletes:      ${replaces} <= ${VERSION}

%description
moult is a Qt platform theme and style configured from one JSON file, taking
its colours from KDE colour schemes and recolouring open apps when they change.
It is Reynard's copy of qtengine.

%install
cp -a "$stage/." %{buildroot}/

%files
$(cd "$stage" && find . \( -type f -o -type l \) -printf '/%P\n' | sort)

%changelog
* $(date '+%a %b %d %Y') packages <actions@github.com> - ${VERSION}-${RELEASE}
- Automated build
SPEC

    rpmbuild --define "_topdir $rpmbuild" -bb "$rpmbuild/SPECS/$name.spec" 2>&1
    rpm_file=$(find "$rpmbuild/RPMS" -name "$name-${VERSION}-*.rpm" | head -1)
    [[ -f $rpm_file ]] || die "$name RPM not found after build"
    cp "$rpm_file" /output/
    rpm -qp --list "$rpm_file"
    ok "$name RPM ready"
}

build_rpm moult 6 qtengine
build_rpm moult-qt5 5 qtengine-qt5
