#pragma once

#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>

#include <chrono>
#include <cstdint>
#include <set>
#include <vector>

// Tells which of the windows someone is showing pictures of have drawn something
// new, so that one that rests needs no new picture.
class CAnarchyRedraws {
public:
  ~CAnarchyRedraws();

  // Instead of those from before. None at all stops it. `pause` is how long to
  // gather before each telling.
  void watch(const std::vector<uintptr_t> &windows, std::chrono::milliseconds pause);

private:
  void drew(uintptr_t window, const WP<CWLSurfaceResource> &surface);
  void tell();

  std::vector<CHyprSignalListener> m_commits;
  std::set<uintptr_t> m_drew;
  std::chrono::milliseconds m_pause{33};
  std::chrono::steady_clock::time_point m_told;
  SP<CEventLoopTimer> m_timer;
};
