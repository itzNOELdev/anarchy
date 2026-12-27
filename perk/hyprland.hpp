#pragma once

// Hyprland's cursor and input managers keep the theme, the shape last asked for
// and the buttons held down to themselves, with nothing to ask them by. Opening
// their classes here leaves their layout alone. The standard headers come first
// so they are not opened along with them.
#include <any>
#include <array>
#include <chrono>
#include <condition_variable>
#include <deque>
#include <functional>
#include <list>
#include <map>
#include <mutex>
#include <optional>
#include <ranges>
#include <set>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_map>
#include <variant>
#include <vector>

#include <hyprland/src/plugins/PluginAPI.hpp>

#define private public
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/cursor/CursorManager.hpp>
#undef private

#include <hyprland/src/pointer/PointerManager.hpp>
