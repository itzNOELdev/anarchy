#include "cursor.hpp"

#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>
#include <hyprland/src/protocols/core/Seat.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include <drm_fourcc.h>

#include <algorithm>
#include <cmath>
#include <numbers>

using namespace std::chrono_literals;

namespace {
  // A mouse can report a thousand times a second. The path reads the same from
  // one place in eight.
  constexpr auto SAMPLE = 8ms;
  constexpr auto GROW = 180ms;
  constexpr auto HOLD = 450ms;
  constexpr auto SHRINK = 220ms;
  constexpr auto PREVIEW = 900ms;

  bool animated() {
    static auto PENABLED = CConfigValue<Config::INTEGER>("animations:enabled");
    return *PENABLED;
  }
}

namespace Perk {
  Cursor::Cursor(HANDLE plugin) {
    using namespace Config::Values;
    m_shakeOn = makeShared<CBoolValue>("plugin:perk:shake", "Enlarge the cursor while the mouse is shaken", true);
    m_size = makeShared<CFloatValue>("plugin:perk:size", "How many times its size a shaken cursor grows to", 4.F, SFloatValueOptions{.min = 1.F, .max = 10.F});
    m_needed = makeShared<CFloatValue>("plugin:perk:needed", "How many times over the pointer crosses its own ground to count as a shake", 3.5F,
                                       SFloatValueOptions{.min = 1.F, .max = 20.F});
    m_turnOn = makeShared<CBoolValue>("plugin:perk:turn", "Turn the resize arrow with the edge under it, for a theme whose arrows are one drawing", false);
    m_effectName = makeShared<CStringValue>("plugin:perk:effect", "How the cursor leans as it moves: none, tilt, rotate or stretch", "none");
    for (const SP<IValue> &value : std::initializer_list<SP<IValue>>{m_shakeOn, m_size, m_needed, m_turnOn, m_effectName})
      if (!HyprlandAPI::addConfigValueV2(plugin, value))
        throw std::runtime_error(std::string("[perk] Failed to register ") + value->name());

    m_timer = makeShared<CEventLoopTimer>(std::nullopt, [this](SP<CEventLoopTimer>, void *) { onTimer(); }, nullptr);
    g_pEventLoopManager->addTimer(m_timer);

    auto &events = Event::bus()->m_events;
    m_moveListener = events.input.mouse.move.listen([this](const Vector2D &, Event::SCallbackInfo &) { onMove(); });
    m_changeListener = Pointer::mgr()->m_events.cursorChanged.listen([this] { onChanged(); });
  }

  Cursor::~Cursor() {
    if (g_pEventLoopManager)
      g_pEventLoopManager->removeTimer(m_timer);
    putBack();
  }

  void Cursor::preview() {
    if (paused() || (!m_shown && !take()))
      return;
    m_until = Clock::now() + PREVIEW;
    m_enlarging = true;
    m_timer->updateTimeout(0ms);
  }

  // Runs on every report from the mouse, so it does next to nothing until one
  // comes that matters. The cursor itself only ever changes from the timer.
  void Cursor::onMove() {
    const auto now = Clock::now();
    if (now - m_sampled < SAMPLE)
      return;
    m_sampled = now;

    if (const auto effect = effectNamed(m_effectName->value()); effect != m_effect) {
      m_effect = effect;
      m_lean.reset();
      // Stands the cursor back up if the last effect left it leaning.
      if (!m_timer->armed())
        m_timer->updateTimeout(0ms);
    }

    if (m_shakeOn->value()) {
      const auto at = Pointer::mgr()->untransformedPosition();
      // A drag that goes back and forth is a drawing, or a selection.
      if (!g_pInputManager->m_currentlyHeldButtons.empty())
        m_shake.reset();
      else if (m_shake.add(now, {at.x, at.y}, m_needed->value()) && !paused()) {
        m_until = std::max(m_until, now + HOLD);
        if (!m_enlarging || m_to == 1) {
          m_enlarging = true;
          m_timer->updateTimeout(0ms);
        }
      }
    }

    if ((m_effect != Effect::None || heading()) && !m_enlarging && !m_timer->armed())
      m_timer->updateTimeout(0ms);
  }

  void Cursor::onTimer() {
    const auto now = Clock::now();
    if (m_enlarging)
      return m_timer->updateTimeout(grow(now));
    if (const auto to = heading())
      return m_timer->updateTimeout(turn(now, *to));
    m_turning.reset();
    m_heading.reset();
    m_timer->updateTimeout(lean(now));
  }

  std::optional<Time::steady_dur> Cursor::grow(Clock::time_point now) {
    const auto done = [&] {
      m_enlarging = false;
      m_zoom = m_from = m_to = 1;
      m_large = {};
      m_lean.reset();
      m_pose = {};
      putBack();
      return std::optional<Time::steady_dur>{};
    };

    if (!m_shown && !take())
      return done();
    if (!m_large) {
      loadLarge();
      if (!m_large)
        return done();
      lock();
    }

    // Growing, or shrinking back once the shaking is over.
    const double to = now < m_until && !paused() ? m_size->value() : 1;
    if (to != m_to) {
      m_from = m_zoom;
      m_to = to;
      m_started = now;
      m_over = !animated() ? 0ms : to > m_from ? GROW : SHRINK;
    }

    const double t = m_over > 0ms ? std::clamp(std::chrono::duration<double>(now - m_started) / m_over, 0.0, 1.0) : 1;
    m_zoom = std::lerp(m_from, m_to, 1 - std::pow(1 - t, 3));
    if (t == 1 && m_to == 1)
      return done();
    show(m_large, m_zoom);
    return t < 1 ? frame() : std::max<Time::steady_dur>(m_until - now, 1ms);
  }

  std::optional<Time::steady_dur> Cursor::lean(Clock::time_point now) {
    if (m_effect == Effect::None || paused()) {
      putBack();
      return std::nullopt;
    }

    const auto at = Pointer::mgr()->untransformedPosition();
    const auto pose = m_lean.add(now, {at.x, at.y}, m_effect);
    if (pose.upright()) {
      m_pose = {};
      putBack();
    } else if ((!m_shown && !take()) || (!pose.near(m_pose) && !showLeaning(pose))) {
      putBack();
      return std::nullopt;
    }
    if (m_shown && m_real.isSurface)
      if (const auto surface = m_real.surface.lock(); surface && surface->resource())
        surface->resource()->frame(Time::steadyNow());
    return m_lean.settled() ? std::nullopt : std::optional<Time::steady_dur>{frame()};
  }

  std::optional<Time::steady_dur> Cursor::turn(Clock::time_point now, double to) {
    const double heading = m_turning.add(now, to);
    if (!m_shown || !m_heading || std::abs(between(heading, *m_heading)) > 0.004) {
      const auto picture = m_shown || take() ? arrow(heading) : Picture{};
      if (!picture) {
        m_turning.reset();
        m_heading.reset();
        putBack();
        return std::nullopt;
      }
      m_heading = heading;
      show(picture, 1);
    }
    return m_turning.settled() ? std::nullopt : std::optional<Time::steady_dur>{frame()};
  }

  std::optional<double> Cursor::heading() const {
    if (!m_turnOn->value() || (m_shown ? m_real.isSurface : !!Pointer::mgr()->currentCursorImage().surface))
      return std::nullopt;
    const auto named = headingOf(Pointer::Cursor::mgr()->m_lastCursorName);
    if (!named || !animated() || paused())
      return std::nullopt;
    // While resizing, it says what is being resized.
    if (!g_pInputManager->m_currentlyHeldButtons.empty())
      return named;

    using namespace Desktop::View;
    const auto at = Pointer::mgr()->untransformedPosition();
    const auto window = Desktop::viewState()->hitTest().windowAt(at, RESERVED_EXTENTS | INPUT_EXTENTS | ALLOW_FLOATING);
    if (!window)
      return named;
    // Hyprland resizes from the edge of what the app draws, and Collar from the
    // top of its bar.
    const auto box = g_pInputManager->m_borderIconDirection != BORDERICON_NONE ? window->getWindowMainSurfaceBox() : window->getWindowBoxUnified(RESERVED_EXTENTS);
    const auto way = headingAt({at.x, at.y}, Area{box.x, box.y, box.width, box.height}, window->presentation().rounding(), window->presentation().roundingPower());
    // An arrow for something inside the window knows better.
    return !way || std::abs(between(*way, *named)) > std::numbers::pi / 3 ? named : way;
  }

  // A game has the mouse to itself, and a film has no use for a big cursor.
  bool Cursor::paused() const {
    const auto monitor = State::monitorState()->query().vec(Pointer::mgr()->untransformedPosition()).run();
    return !monitor || Fullscreen::controller()->hasFullscreen(monitor);
  }

  // Remembers the cursor that is up now. False when there is none.
  bool Cursor::take() {
    const auto &image = Pointer::mgr()->currentCursorImage();
    m_commitListener.reset();
    m_real = {.isSurface = !!image.surface, .surface = image.surface, .buffer = image.pBuffer, .hotspot = image.hotspot, .scale = image.scale, .size = image.size};
    if (!image.surface)
      return !!image.pBuffer;

    const auto surface = image.surface.lock();
    if (!surface || !surface->resource())
      return false;
    m_commitListener = surface->resource()->m_events.commit.listen([this] {
      // The app drew its cursor again under ours.
      const auto surface = m_real.surface.lock();
      if (!m_shown || !surface || !surface->resource())
        return;
      m_real.size = surface->resource()->m_current.bufferSize;
      m_real.scale = surface->resource()->m_current.scale;
      if (!m_enlarging)
        showLeaning(m_pose);
    });
    return true;
  }

  void Cursor::putBack() {
    if (m_shown) {
      m_shown = false;
      m_commitListener.reset();
      m_ours = true;
      const auto &cursors = Pointer::Cursor::mgr();
      if (m_real.isSurface)
        cursors->setCursorSurface(m_real.surface.lock(), m_real.hotspot);
      else
        cursors->setCursorFromName(m_real.buffer ? cursors->m_lastCursorName : "left_ptr");
      m_ours = false;
    }
    m_real = {};
    // Last, while what is left of the big one can still be cleared away.
    unlock();
  }

  void Cursor::onChanged() {
    if (m_ours)
      return;
    if (!m_shown) {
      // Before the arrow is seen pointing the way it was drawn.
      if (const auto to = m_enlarging ? std::nullopt : heading())
        m_timer->updateTimeout(turn(Clock::now(), *to));
      return;
    }
    // The app or Hyprland set another cursor over ours.
    m_shown = false;
    if (!take()) {
      // It hid it. Nothing to enlarge until it is back.
      m_real = {};
      m_enlarging = false;
      m_zoom = m_from = m_to = 1;
      m_large = {};
      unlock();
      return;
    }
    if (m_enlarging) {
      loadLarge();
      if (m_large)
        show(m_large, m_zoom);
    } else if (const auto to = heading())
      m_timer->updateTimeout(turn(Clock::now(), *to));
    else {
      m_turning.reset();
      m_heading.reset();
      if (m_effect == Effect::None || !showLeaning(m_pose))
        m_real = {};
    }
  }

  void Cursor::show(const Picture &picture, double zoom) {
    const float scale = picture.scale / zoom;
    m_ours = m_shown = true;
    Pointer::mgr()->setCursorBuffers({{.pBuffer = picture.buffer, .hotspot = picture.hotspot / scale, .size = picture.buffer->size, .scale = scale}});
    m_ours = false;
  }

  bool Cursor::showLeaning(const Pose &pose) {
    Picture picture;
    if (m_real.isSurface) {
      const auto *pixels = surfacePixels();
      if (!pixels)
        return false;
      picture = posed(pixels->data(), 4 * m_real.size.x, m_real.size, m_real.hotspot * m_real.scale, m_real.scale, pose);
    } else {
      const auto [pixels, format, bytes] = m_real.buffer->beginDataPtr(0);
      if (pixels && format == DRM_FORMAT_ARGB8888)
        picture = posed(pixels, m_real.buffer->shm().stride, m_real.size, m_real.hotspot * m_real.scale, m_real.scale, pose);
      m_real.buffer->endDataPtr();
    }
    if (!picture)
      return false;
    m_pose = pose;
    show(picture, 1);
    return true;
  }

  // The app's own pixels, when they are ones we can read.
  std::vector<uint8_t> *Cursor::surfacePixels() const {
    const auto surface = m_real.surface.lock();
    const auto resource = surface ? surface->resource() : nullptr;
    if (!resource || !resource->m_role || resource->m_role->role() != SURFACE_ROLE_CURSOR)
      return nullptr;
    const auto &texture = resource->m_current.texture;
    if (!texture || (texture->m_drmFormat && texture->m_drmFormat != DRM_FORMAT_ARGB8888))
      return nullptr;
    auto &pixels = CCursorSurfaceRole::cursorPixelData(resource);
    return m_real.size.x > 0 && m_real.size.y > 0 && pixels.size() == size_t(4 * m_real.size.x * m_real.size.y) ? &pixels : nullptr;
  }

  // An app that draws its own cursor hands over a small picture. When it is a
  // copy of one of the theme's, the theme's is drawn large in its place, and
  // the arrow otherwise.
  void Cursor::loadLarge() {
    std::string shape = Pointer::Cursor::mgr()->m_lastCursorName;
    if (m_real.isSurface) {
      const auto *pixels = surfacePixels();
      shape = pixels ? shapeOf(*pixels, m_real.size) : "";
    }
    m_large = themed(shape.empty() ? "default" : shape, m_size->value());
  }

  // Hyprland redraws the cursor's own plane on every change of size, on the CPU
  // for NVIDIA. For the moment it is big, it is drawn with the desktop instead.
  void Cursor::lock() {
    for (const auto &monitor : State::monitorState()->monitors()) {
      Pointer::mgr()->lockSoftwareForMonitor(monitor);
      m_locked.emplace_back(monitor);
    }
  }

  void Cursor::unlock() {
    for (const auto &ref : std::exchange(m_locked, {}))
      if (const auto monitor = ref.lock())
        Pointer::mgr()->unlockSoftwareForMonitor(monitor);
  }

  Time::steady_dur Cursor::frame() const {
    float hz = 60;
    for (const auto &monitor : State::monitorState()->monitors())
      hz = std::max(hz, monitor->m_refreshRate);
    return std::chrono::duration_cast<Time::steady_dur>(std::chrono::duration<double>(1 / hz));
  }
}
