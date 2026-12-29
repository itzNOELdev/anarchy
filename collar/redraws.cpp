#define WLR_USE_UNSTABLE

#include "redraws.hpp"

#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/ipc/s2/S2.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>

#include <algorithm>
#include <format>
#include <string>

CAnarchyRedraws::~CAnarchyRedraws() {
  if (m_timer && g_pEventLoopManager)
    g_pEventLoopManager->removeTimer(m_timer);
}

void CAnarchyRedraws::watch(const std::vector<uintptr_t> &windows, std::chrono::milliseconds pause) {
  m_pause = pause;
  m_commits.clear();
  // What the ones still watched drew just now is yet to be told.
  std::erase_if(m_drew, [&windows](uintptr_t window) { return std::ranges::find(windows, window) == windows.end(); });
  if (m_timer && m_drew.empty())
    m_timer->updateTimeout(std::nullopt);

  for (const auto &window : Desktop::windowState()->windows()) {
    const auto ADDRESS = (uintptr_t)window.get();
    if (!validMapped(window) || std::ranges::find(windows, ADDRESS) == windows.end())
      continue;
    const auto SURFACE = window->wlSurface() ? window->wlSurface()->resource() : nullptr;
    if (!SURFACE)
      continue;
    // Videos and web pages are often drawn on surfaces of their own.
    SURFACE->breadthfirst(
        [this, ADDRESS](SP<CWLSurfaceResource> surface, const Vector2D &, void *) {
          m_commits.push_back(surface->m_events.commit.listen([this, ADDRESS, weak = WP<CWLSurfaceResource>(surface)] { drew(ADDRESS, weak); }));
        },
        nullptr);
  }
}

void CAnarchyRedraws::drew(uintptr_t window, const WP<CWLSurfaceResource> &surface) {
  const auto SURFACE = surface.lock();
  // Many apps commit without having drawn anything.
  if (!SURFACE || !(SURFACE->m_current.updated.bits.buffer || SURFACE->m_current.updated.bits.damage))
    return;
  if (!m_drew.insert(window).second || (m_timer && m_timer->armed()))
    return;
  if (!m_timer) {
    m_timer = makeShared<CEventLoopTimer>(std::nullopt, [this](SP<CEventLoopTimer>, void *) { tell(); }, nullptr);
    g_pEventLoopManager->addTimer(m_timer);
  }
  // The first after a rest is told at once.
  const auto SINCE = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - m_told);
  m_timer->updateTimeout(std::max(m_pause - SINCE, std::chrono::milliseconds(0)));
}

void CAnarchyRedraws::tell() {
  m_told = std::chrono::steady_clock::now();
  std::string list;
  for (const auto &window : m_drew)
    list += std::format("{}{:x}", list.empty() ? "" : ":", window);
  m_drew.clear();
  if (!list.empty())
    IPC::Socket2::sock()->postEvent({.event = "custom", .data = "anarchy-redraws," + list});
}
