cmake_minimum_required(VERSION 3.21)
project(stash LANGUAGES CXX)

# Stash is packaged into /usr, and a build that names no prefix (bin/build,
# the Arch package) has always looked for its plugins there.
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX /usr CACHE PATH "Install prefix" FORCE)
endif()
include(GNUInstallDirs)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

# The tests are built unless -DBUILD_TESTING=OFF, which a package can pass
# to build Stash alone, without Qt Test.
option(BUILD_TESTING "Build the tests" ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Concurrent)
# On Qt 6.10+, Qt6Gui no longer auto-loads Qt6::GuiPrivate; request it
# explicitly so Wayland xdg-foreign-v2 support stays enabled.
set(QT_NO_PRIVATE_MODULE_WARNING ON)
find_package(Qt6 QUIET OPTIONAL_COMPONENTS GuiPrivate)
if(BUILD_TESTING)
  find_package(Qt6 REQUIRED COMPONENTS Test)
endif()
find_package(PkgConfig REQUIRED)
pkg_check_modules(GIO REQUIRED IMPORTED_TARGET gio-2.0 gio-unix-2.0)
pkg_check_modules(FONTCONFIG REQUIRED IMPORTED_TARGET fontconfig)
pkg_check_modules(WAYLAND_CLIENT IMPORTED_TARGET wayland-client)
pkg_check_modules(VTERM IMPORTED_TARGET vterm)
find_package(ZLIB REQUIRED)

# Everything but main.cpp, shared by the app and the tests, so a new source
# file in src/ needs no line here.
file(GLOB stash_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM stash_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(stash_core STATIC ${stash_sources})
target_include_directories(stash_core PUBLIC src)
target_link_libraries(stash_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus Qt6::Concurrent
  PkgConfig::GIO PkgConfig::FONTCONFIG ZLIB::ZLIB)
if(VTERM_FOUND)
  target_link_libraries(stash_core PUBLIC PkgConfig::VTERM)
  target_compile_definitions(stash_core PRIVATE STASH_HAVE_LIBVTERM=1)
  message(STATUS "libvterm cell-grid terminal: enabled")
else()
  message(STATUS "libvterm cell-grid terminal: disabled (fallback mode)")
endif()
if(WAYLAND_CLIENT_FOUND AND TARGET Qt6::GuiPrivate)
  target_link_libraries(stash_core PUBLIC Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT)
  target_compile_definitions(stash_core PRIVATE STASH_WAYLAND_FOREIGN=1)
  message(STATUS "Wayland xdg-foreign-v2 transient-parent support: enabled")
elseif(WAYLAND_CLIENT_FOUND)
  message(WARNING "wayland-client found but Qt6::GuiPrivate missing; Wayland xdg-foreign-v2 transient parents disabled")
else()
  message(STATUS "Wayland xdg-foreign-v2 transient-parent support: disabled")
endif()
target_compile_options(stash_core PUBLIC -Wall -Wextra)

# Precompile Stash's QML and JS with qmlcachegen so cold start loads compiled
# bytecode/C++ from the binary instead of parsing QML on launch. Optional
# preview viewers (QtQuick.Pdf, QtMultimedia) stay uncompiled resources so
# builds without optional Qt modules still succeed.
file(GLOB stash_qml_files CONFIGURE_DEPENDS src/*.qml src/*.js)
set(stash_optional_qml
  ${CMAKE_SOURCE_DIR}/src/PdfPreview.qml
  ${CMAKE_SOURCE_DIR}/src/MediaPreview.qml
)
list(REMOVE_ITEM stash_qml_files ${stash_optional_qml})
foreach(f IN LISTS stash_qml_files stash_optional_qml)
  get_filename_component(name "${f}" NAME)
  set_source_files_properties("${f}" PROPERTIES QT_RESOURCE_ALIAS "${name}")
endforeach()
qt_add_qml_module(stash_core
  URI StashUI
  VERSION 1.0
  RESOURCE_PREFIX /
  OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/StashUI"
  NO_PLUGIN
  QML_FILES ${stash_qml_files}
  RESOURCES ${stash_optional_qml}
)

file(GLOB stash_i18n_files CONFIGURE_DEPENDS src/i18n/*.json)
qt_add_resources(stash_core "stash_assets"
  PREFIX "/"
  BASE src
  FILES src/nearby.py src/reynard.svg ${stash_i18n_files}
)

add_executable(stash src/main.cpp)
target_link_libraries(stash PRIVATE stash_core)

# Where an installed Stash finds its bundled plugins: /usr/share/stash/plugins
# for the usual -DCMAKE_INSTALL_PREFIX=/usr.
target_compile_definitions(stash_core PRIVATE
  STASH_PACKAGED_PLUGINS="${CMAKE_INSTALL_FULL_DATADIR}/stash/plugins")

if(BUILD_TESTING)
  # The tests compile the same sources, run offscreen, and read the QML they
  # check straight from src/, or whole windows from the resources.
  enable_testing()

  function(stash_add_test)
    cmake_parse_arguments(ARG "" "NAME" "SOURCES" ${ARGN})
    add_executable(${ARG_NAME} ${ARG_SOURCES} tests/test_helpers.h)
    target_link_libraries(${ARG_NAME} PRIVATE stash_core Qt6::Test)
    # Keep stash_core/stash at Release -O3 while compiling test harnesses at -O1
    # for fast parallel builds.
    target_compile_options(${ARG_NAME} PRIVATE $<$<NOT:$<CONFIG:Debug>>:-O1>)
    # The bundled plugins, which the tests run against stubs.
    target_compile_definitions(${ARG_NAME} PRIVATE STASH_PLUGINS="${CMAKE_SOURCE_DIR}/plugins")
    add_test(NAME ${ARG_NAME} COMMAND ${ARG_NAME})
    set_tests_properties(${ARG_NAME} PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)
  endfunction()

  stash_add_test(NAME test_fileops SOURCES tests/test_fileops.cpp)
  stash_add_test(NAME test_ui SOURCES tests/test_ui.cpp)
  stash_add_test(NAME test_media SOURCES tests/test_media.cpp)
  stash_add_test(NAME test_places_disks SOURCES tests/test_places_disks.cpp)
  stash_add_test(NAME test_plugins SOURCES tests/test_plugins.cpp)
  stash_add_test(NAME test_theme_chooser SOURCES tests/test_theme_chooser.cpp)
  add_dependencies(test_theme_chooser stash)
  stash_add_test(NAME test_i18n SOURCES tests/test_i18n.cpp)
  add_test(NAME test_nearby COMMAND /usr/bin/python3 -IB ${CMAKE_SOURCE_DIR}/tests/test_nearby.py)
endif()

# `cmake --install build` (with DESTDIR for a package) puts Stash where a
# package does, so a packager needs no list of files of their own. Tests stay
# out of it.
install(TARGETS stash RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/stash.desktop share/stash-chooser.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
# Other apps' Open and Save dialogs: `stash chooser` is an xdg-desktop-portal
# FileChooser backend, which D-Bus starts on demand.
install(FILES share/stash.portal DESTINATION ${CMAKE_INSTALL_DATADIR}/xdg-desktop-portal/portals)
# D-Bus starts the chooser and FileManager1 by their full path, so it's the
# one this install puts stash at, not the /usr/bin the source names.
foreach(service org.freedesktop.impl.portal.desktop.stash.service org.reynard.stash.FileManager1.service)
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/share/${service}")
  file(READ "share/${service}" service_body)
  string(REPLACE "/usr/bin/stash" "${CMAKE_INSTALL_FULL_BINDIR}/stash" service_body "${service_body}")
  file(WRITE "${CMAKE_BINARY_DIR}/${service}" "${service_body}")
  install(FILES "${CMAKE_BINARY_DIR}/${service}" DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
endforeach()
install(FILES share/stash.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE NOTICE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/stash)
install(FILES README.md docs/plugins.md DESTINATION ${CMAKE_INSTALL_DOCDIR})
# The bundled plugins keep their modes, so their commands stay executable.
install(DIRECTORY plugins DESTINATION ${CMAKE_INSTALL_DATADIR}/stash USE_SOURCE_PERMISSIONS)
