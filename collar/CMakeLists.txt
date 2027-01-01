cmake_minimum_required(VERSION 3.27)

# The VERSION file names the upstream release Reynard's copy is at.
file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" COLLAR_VERSION LIMIT_COUNT 1)

project(collar
  DESCRIPTION "Titlebars for Reynard's floating workspace mode"
  VERSION ${COLLAR_VERSION}
  LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 23)

set(SRC main.cpp barDeco.cpp BarPassElement.cpp appName.cpp iconMatch.cpp decorationMode.cpp redraws.cpp)

# Built as collar.so (no lib prefix). Reynard loads it from the fixed path
# /usr/lib64/collar/collar.so. The Hyprland-facing plugin
# name stays "hyprbars" so the hl.plugin.hyprbars Lua namespace is unchanged.
add_library(collar SHARED ${SRC})
set_target_properties(collar PROPERTIES PREFIX "")
# Hyprland exposes inline globals through its headers, so whole-library hidden
# visibility breaks the host API. Our own types/globals have unique ReynardFloating names.
target_compile_options(collar PRIVATE -fno-gnu-unique)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET
  hyprland
  hyprgraphics
  libdrm
  libinput
  libudev
  pixman-1
  wayland-server
  xkbcommon
)
target_link_libraries(collar PRIVATE rt PkgConfig::deps)

install(TARGETS collar LIBRARY DESTINATION lib64/collar)
