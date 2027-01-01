cmake_minimum_required(VERSION 3.27)

file(STRINGS "${CMAKE_CURRENT_SOURCE_DIR}/VERSION" PERK_VERSION LIMIT_COUNT 1)

project(perk
  DESCRIPTION "Shake to find the cursor, and cursor effects, for Reynard's Hyprland"
  VERSION ${PERK_VERSION}
  LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 23)

# Built as perk.so (no lib prefix). Reynard loads it from the fixed path
# /usr/lib64/perk/perk.so.
add_library(perk SHARED main.cpp cursor.cpp picture.cpp melt.cpp motion.cpp)
set_target_properties(perk PROPERTIES PREFIX "")
# Hyprland exposes inline globals through its headers, so whole-library hidden
# visibility breaks the host API.
target_compile_options(perk PRIVATE -Wall -fno-gnu-unique)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET
  hyprland
  hyprcursor
  cairo
  libdrm
  libinput
  libudev
  librsvg-2.0
  pixman-1
  wayland-server
  xcursor
  xkbcommon
)
target_link_libraries(perk PRIVATE PkgConfig::deps)

install(TARGETS perk LIBRARY DESTINATION lib64/perk)
