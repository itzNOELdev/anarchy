cmake_minimum_required(VERSION 3.27)

file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" ROAM_VERSION LIMIT_COUNT 1)

project(roam
  DESCRIPTION "Zooms a workspace out, for Anarchy's Atlas layout"
  VERSION ${ROAM_VERSION}
  LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 23)

# Built as roam.so (no lib prefix). Anarchy loads it from the fixed path
# /usr/lib/roam/roam.so.
add_library(roam SHARED main.cpp)
set_target_properties(roam PROPERTIES PREFIX "")
# Hyprland exposes inline globals through its headers, so whole-library hidden
# visibility breaks the host API.
target_compile_options(roam PRIVATE -Wall -fno-gnu-unique)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET hyprland cairo libdrm pixman-1)
target_link_libraries(roam PRIVATE PkgConfig::deps)

install(TARGETS roam LIBRARY DESTINATION lib/roam)
