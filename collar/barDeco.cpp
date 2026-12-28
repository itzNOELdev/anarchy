#include "barDeco.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/state/LayerState.hpp>
#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/helpers/MiscFunctions.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/animation/AnimationTree.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/config/supplementary/executor/Executor.hpp>
#include <hyprland/src/config/shared/actions/ConfigActions.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/state/MonitorState.hpp>

#include "globals.hpp"
#include "BarPassElement.hpp"
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>
#include "appName.hpp"
#include "decorationMode.hpp"
#include <hyprgraphics/image/Image.hpp>

#include <algorithm>
#include <climits>

using namespace Render::GL;

static CHyprColor configColor(Config::INTEGER color) { return CHyprColor{static_cast<uint64_t>(color)}; }

static std::string windowCommand(std::string command, const PHLWINDOW &window) {
  // Resolve the decoration owner synchronously. An asynchronously spawned
  // command must not choose its target from whatever happens to be focused.
  constexpr std::string_view token = "%WINDOW%";
  const auto address = std::format("0x{:x}", reinterpret_cast<uintptr_t>(window.get()));
  size_t offset = 0;
  while ((offset = command.find(token, offset)) != std::string::npos) {
    command.replace(offset, token.size(), address);
    offset += address.size();
  }
  return command;
}

CAnarchyFloatingHyprBar::CAnarchyFloatingHyprBar(PHLWINDOW pWindow) : IHyprWindowDecoration(pWindow) {
  m_pWindow = pWindow;

  if (const auto PMONITOR = pWindow->m_monitor.lock())
    PMONITOR->m_scheduledRecalc = true;

  // button events
  m_pMouseButtonCallback =
      Event::bus()->m_events.input.mouse.button.listen([&](IPointer::SButtonEvent e, Event::SCallbackInfo &info) { onMouseButton(info, e); });
  m_pTouchDownCallback = Event::bus()->m_events.input.touch.down.listen([&](ITouch::SDownEvent e, Event::SCallbackInfo &info) { onTouchDown(info, e); });
  m_pTouchUpCallback = Event::bus()->m_events.input.touch.up.listen([&](ITouch::SUpEvent e, Event::SCallbackInfo &info) { onTouchUp(info, e); });

  // move events
  m_pTouchMoveCallback = Event::bus()->m_events.input.touch.motion.listen([&](ITouch::SMotionEvent e, Event::SCallbackInfo &info) { onTouchMove(info, e); });
  m_pMouseMoveCallback = Event::bus()->m_events.input.mouse.move.listen([&](Vector2D c, Event::SCallbackInfo &info) { onMouseMove(c); });

  Animation::mgr()->createAnimation(configColor(g_pAnarchyFloatingGlobalState->config.barColor->value()), m_cRealBarColor,
                                    Config::animationTree()->getAnimationPropertyConfig("border"), pWindow, AVARDAMAGE_NONE);
  m_cRealBarColor->setUpdateCallback([&](auto) { damageEntire(); });
}

CAnarchyFloatingHyprBar::~CAnarchyFloatingHyprBar() {
  clearTopEdgeCursor();
  if (g_pAnarchyFloatingGlobalState)
    std::erase(g_pAnarchyFloatingGlobalState->bars, m_self);
}

Config::INTEGER CAnarchyFloatingHyprBar::barHeight() const {
  const auto &CONFIG = g_pAnarchyFloatingGlobalState->config;
  return m_card ? CONFIG.cardHeight->value() : CONFIG.barHeight->value();
}

std::vector<SAnarchyFloatingHyprButton> &CAnarchyFloatingHyprBar::buttons() const {
  static std::vector<SAnarchyFloatingHyprButton> NONE;
  return m_card ? NONE : g_pAnarchyFloatingGlobalState->buttons;
}

SDecorationPositioningInfo CAnarchyFloatingHyprBar::getPositioningInfo() {
  const auto HEIGHT = std::max<Config::INTEGER>(0, barHeight());
  const auto ENABLED = g_pAnarchyFloatingGlobalState->config.enabled->value();
  const auto PRECEDENCE = g_pAnarchyFloatingGlobalState->config.barPrecedenceOverBorder->value();

  SDecorationPositioningInfo info;
  info.policy = m_hidden ? DECORATION_POSITION_ABSOLUTE : DECORATION_POSITION_STICKY;
  info.edges = DECORATION_EDGE_TOP;
  info.priority = PRECEDENCE ? 10005 : 5000;
  info.reserved = true;
  info.desiredExtents = {{0, m_hidden || !ENABLED ? 0 : HEIGHT}, {0, 0}};
  return info;
}

void CAnarchyFloatingHyprBar::onPositioningReply(const SDecorationPositioningReply &reply) {
  if (reply.assignedGeometry.size() != m_bAssignedBox.size())
    m_bWindowSizeChanged = true;

  m_bAssignedBox = reply.assignedGeometry;
}

std::string CAnarchyFloatingHyprBar::getDisplayName() { return "Hyprbar"; }

void CAnarchyFloatingHyprBar::letPointerPass(const bool pass) {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW || pass == m_passed || (pass && !m_behind))
    return;
  m_passed      = pass;
  auto &noFocus = PWINDOW->m_ruleApplicator->noFocus();
  if (pass)
    noFocus = Desktop::Types::COverridableVar<bool>(true, Desktop::Types::PRIORITY_SET_PROP);
  else
    noFocus.unset(Desktop::Types::PRIORITY_SET_PROP);
}

bool CAnarchyFloatingHyprBar::inputIsValid(const bool forCard) {
  const auto PWINDOW = m_pWindow.lock();
  if (m_hidden || m_card != forCard || !validMapped(PWINDOW) || !g_pAnarchyFloatingGlobalState->config.enabled->value())
    return false;

  if (g_pSeatManager->m_seatGrab && (!PWINDOW->wlSurface() || !g_pSeatManager->m_seatGrab->accepts(PWINDOW->wlSurface()->resource())))
    return false;

  const auto MOUSE = g_pInputManager->getMouseCoordsInternal();
  // Where the pointer is on the screen, which isn't where it is among the windows
  // while Roam's camera is away.
  const auto POINTER = Pointer::mgr()->position();
  auto PMONITOR = State::monitorState()->query().vec(POINTER).run();

  if (!PMONITOR)
    return false;

  Desktop::CViewHitTester hitTester{*Desktop::viewState()};

  const auto WINDOWATCURSOR = hitTester.windowAt(MOUSE, Desktop::View::RESERVED_EXTENTS | Desktop::View::INPUT_EXTENTS | Desktop::View::ALLOW_FLOATING);

  auto focusState = Desktop::focusState();
  auto window = focusState->window();

  // The focused window's bar can sit under another window, and a press there
  // belongs to that window.
  // The pointer passes cards by, and nothing tiled lies over a card's bar but a
  // window made to fill the screen.
  if (const auto FILLING = forCard && PWINDOW->m_workspace ? Fullscreen::controller()->getFullscreenWindow(PWINDOW->m_workspace) : nullptr; FILLING && FILLING != PWINDOW)
    return false;
  const bool ONCARD = forCard && (!WINDOWATCURSOR || !WINDOWATCURSOR->isFloating()) && PWINDOW->m_workspace && PWINDOW->m_workspace->visible();
  if (WINDOWATCURSOR != m_pWindow && !ONCARD && (m_pWindow != window || WINDOWATCURSOR))
    return false;

  PHLLS foundSurface = nullptr;
  Vector2D surfaceCoords;

  // Check Top Layer
  hitTester.layerSurfaceAt(POINTER, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_TOP], &surfaceCoords, &foundSurface);
  if (foundSurface)
    return false;

  // Check Overlay Layer
  hitTester.layerSurfaceAt(POINTER, &PMONITOR->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_OVERLAY], &surfaceCoords, &foundSurface);
  if (foundSurface)
    return false;

  return true;
}

void CAnarchyFloatingHyprBar::onMouseButton(Event::SCallbackInfo &info, IPointer::SButtonEvent e) {
  if (e.button != BTN_LEFT && !(e.button == BTN_MIDDLE && m_tab))
    return;

  if (e.state != WL_POINTER_BUTTON_STATE_PRESSED) {
    // A titlebar drag can finish over a panel or another surface.
    if (m_bDraggingThis || m_bCancelledDown || m_bDragPending)
      handleUpEvent(info);
    return;
  }

  // Every bar hears of a press. Once one has taken it and brought its window up,
  // another window's bar can lie under the pointer.
  if (info.cancelled || !inputIsValid(m_card))
    return;

  // A press on a card's bar brings its window up, or on the count of the windows
  // it hides, runs the command for that.
  if (m_card) {
    const auto COORDS = cursorRelativeToBar();
    const auto WIDTH  = assignedBoxGlobal().w;
    if (m_covered || !VECINRECT(COORDS, 0, 0, WIDTH, barHeight()))
      return;
    info.cancelled     = true;
    m_bCancelledDown   = true;
    // Every tab's window has the same bar in the same spot, so whichever hears
    // of the press first answers for all of them. The middle button closes one.
    if (auto shown = tabs(); !shown.empty()) {
      const auto FRONT = std::ranges::find_if(shown, [](const auto &bar) { return !bar->m_behind; });
      const auto BAR   = FRONT == shown.end() ? m_self.lock() : *FRONT;
      std::vector<SP<CAnarchyFloatingHyprBar>> hidden;
      BAR->fitTabs(shown, hidden);
      const auto ROOM = WIDTH - (hidden.empty() ? 0 : BAR->m_moreWidth);
      if (COORDS.x >= ROOM) {
        if (const auto MORE = g_pAnarchyFloatingGlobalState->config.onMoreClick->value(); !MORE.empty() && e.button == BTN_LEFT)
          Config::Supplementary::executor()->spawn(MORE);
        return;
      }
      const auto TAB = shown[std::clamp<size_t>(COORDS.x * shown.size() / ROOM, 0, shown.size() - 1)];
      if (e.button == BTN_MIDDLE)
        (void)Config::Actions::closeWindow(TAB->m_pWindow.lock());
      else {
        TAB->letPointerPass(false);
        Desktop::focusState()->fullWindowFocus(TAB->m_pWindow.lock(), Desktop::FOCUS_REASON_CLICK);
      }
      return;
    }
    const auto COMMAND = g_pAnarchyFloatingGlobalState->config.onMoreClick->value();
    if (COORDS.x >= WIDTH - m_moreWidth && !COMMAND.empty())
      Config::Supplementary::executor()->spawn(COMMAND);
    else {
      letPointerPass(false);
      Desktop::focusState()->fullWindowFocus(m_pWindow.lock(), Desktop::FOCUS_REASON_CLICK);
    }
    return;
  }

  handleDownEvent(info, std::nullopt);
}

void CAnarchyFloatingHyprBar::onTouchDown(Event::SCallbackInfo &info, ITouch::SDownEvent e) {
  // Don't do anything if you're already grabbed a window with another finger
  if (!inputIsValid() || e.touchID != 0)
    return;

  handleDownEvent(info, e);
}

void CAnarchyFloatingHyprBar::onTouchUp(Event::SCallbackInfo &info, ITouch::SUpEvent e) {
  // A tap on a button, or a double tap, leaves no drag pending, and its press
  // was taken all the same: left armed, the bar would swallow the release of
  // the next mouse click in the window.
  if (!m_bTouchEv || e.touchID != m_touchId || !(m_bDragPending || m_bCancelledDown || m_bDraggingThis))
    return;

  handleUpEvent(info);
}

void CAnarchyFloatingHyprBar::onMouseMove(Vector2D coords) {
  // Hovered buttons are highlighted, so redraw when the pointer moves between
  // them, also with hardware cursors.
  damageOnButtonHover();
  updateTopEdgeCursor();

  if (!m_bDragPending || m_bTouchEv || !validMapped(m_pWindow) || m_touchId != 0)
    return;

  m_bDragPending = false;
  handleMovement();
}

void CAnarchyFloatingHyprBar::onTouchMove(Event::SCallbackInfo &info, ITouch::SMotionEvent e) {
  if (!m_bDragPending || !m_bTouchEv || !validMapped(m_pWindow) || e.touchID != m_touchId)
    return;

  if (!m_bDraggingThis) {
    // Initial setup for dragging a window.
    (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());
    // Pin it so you can change workspaces while dragging a window
    (void)Config::Actions::pinWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_ENABLE, m_pWindow.lock());

    g_layoutManager->beginDragTarget(m_pWindow.lock()->layoutTarget(), MBIND_MOVE);
    m_bDraggingThis = true;
  }
}

void CAnarchyFloatingHyprBar::handleDownEvent(Event::SCallbackInfo &info, std::optional<ITouch::SDownEvent> touchEvent) {
  m_bTouchEv = touchEvent.has_value();
  if (m_bTouchEv)
    m_touchId = touchEvent.value().touchID;

  const auto PWINDOW = m_pWindow.lock();

  auto COORDS = cursorRelativeToBar();
  if (m_bTouchEv) {
    ITouch::SDownEvent e = touchEvent.value();
    PHLMONITOR PMONITOR = nullptr;
    for (auto &m : State::monitorState()->monitors()) {
      if (m->m_name == (!e.device->m_boundOutput.empty() ? e.device->m_boundOutput : "")) {
        PMONITOR = m;
        break;
      }
    }
    PMONITOR = PMONITOR ? PMONITOR : Desktop::focusState()->monitor();
    COORDS = Vector2D(PMONITOR->m_position.x + e.pos.x * PMONITOR->m_size.x, PMONITOR->m_position.y + e.pos.y * PMONITOR->m_size.y) - assignedBoxGlobal().pos();
  }

  const auto HEIGHT = barHeight();
  const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();
  const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
  const auto ALIGNBUTTONS = g_pAnarchyFloatingGlobalState->config.barButtonsAlignment->value();
  const auto ON_DOUBLE_CLICK = g_pAnarchyFloatingGlobalState->config.onDoubleClick->value();

  const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";

  // Hyprland measures its border resize band from the window's content, so for
  // a titled window the band sits under the bar and the edge above the bar
  // never resizes. A press in the band at the bar's top starts that resize here.
  if (!m_bTouchEv && startTopEdgeResize(info, PWINDOW, COORDS))
    return;

  if (!VECINRECT(COORDS, 0, 0, assignedBoxGlobal().w, HEIGHT - 1)) {

    if (m_bDraggingThis) {
      if (m_bTouchEv)
        (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);
      g_layoutManager->endDragTarget();
      LOG(Log::DEBUG, "[hyprbars] Dragging ended on {:x}", (uintptr_t)PWINDOW.get());
    }

    m_bDraggingThis = false;
    m_bDragPending = false;
    m_bTouchEv = false;
    return;
  }

  if (Desktop::focusState()->window() != PWINDOW)
    Desktop::focusState()->fullWindowFocus(PWINDOW, Desktop::FOCUS_REASON_CLICK);

  if (PWINDOW->isFloating())
    Desktop::windowState()->raise(PWINDOW);

  info.cancelled = true;
  m_bCancelledDown = true;

  if (doButtonPress(BARPADDING, BARBUTTONPADDING, HEIGHT, COORDS, BUTTONSRIGHT))
    return;

  if (!ON_DOUBLE_CLICK.empty() &&
      std::chrono::duration_cast<std::chrono::milliseconds>(Time::steadyNow() - m_lastMouseDown).count() < 400 /* Arbitrary delay I found suitable */) {
    Config::Supplementary::executor()->spawn(windowCommand(ON_DOUBLE_CLICK, PWINDOW));
    m_lastMouseDown = {};
    m_bDragPending = false;
  } else {
    m_lastMouseDown = Time::steadyNow();
    m_bDragPending = true;
  }
}

// The band that resizes the window from the top, with the cursor shape that
// says so, or nothing outside it. It runs from a few pixels into the bar out
// over the border and the grab area beyond it, across the bar's width and the
// grab area at its corners. The part above the bar alone is as thin as the
// border and grab area, which is hard to find with nothing pointing it out.
std::string CAnarchyFloatingHyprBar::topEdgeShapeAt(PHLWINDOW window, const Vector2D &coords) {
  static const auto RESIZEONBORDER = CConfigValue<Config::INTEGER>("general:resize_on_border");
  static const auto EXTENDGRAB = CConfigValue<Config::INTEGER>("general:extend_border_grab_area");
  constexpr double INSET = 4;

  if (m_hidden || !*RESIZEONBORDER || !window || !window->isFloating() || Fullscreen::controller()->isFullscreen(window))
    return {};

  const double GRAB = window->presentation().borderSize() + *EXTENDGRAB;
  const double WIDTH = assignedBoxGlobal().w;
  // The band stops short of the buttons, which sit centered in the bar: a
  // press on the top of a tall one is still a press on the button.
  const double HEIGHT = barHeight();
  if (HEIGHT < 1)
    return {};
  double       DEPTH  = std::min(INSET, HEIGHT / 4.0);
  for (const auto &button : buttons())
    DEPTH = std::clamp((HEIGHT - button.size) / 2.0, 0.0, DEPTH);
  if (coords.y >= DEPTH || coords.y < -GRAB || coords.x < -GRAB || coords.x >= WIDTH + GRAB)
    return {};

  if (coords.x < 0)
    return "top_left_corner";
  if (coords.x >= WIDTH)
    return "top_right_corner";
  return "top_side";
}

// Hyprland points out the border it resizes from, but it measures that border
// from the window's content, under the bar, so it never shows over the band
// this bar resizes from. Show it there instead.
void CAnarchyFloatingHyprBar::updateTopEdgeCursor() {
  if (m_bDraggingThis)
    return;

  const auto window = m_pWindow.lock();
  auto shape = topEdgeShapeAt(window, cursorRelativeToBar());
  if (!shape.empty() && (!g_pAnarchyFloatingGlobalState->config.enabled->value() || !inputIsValid()))
    shape.clear();

  if (shape.empty()) {
    clearTopEdgeCursor();
    return;
  }

  auto &owner = g_pAnarchyFloatingGlobalState->topEdgeCursorOwner;
  if (owner == this && shape == m_topEdgeShape)
    return;
  if (owner && owner != this)
    owner->m_topEdgeShape.clear();

  owner = this;
  m_topEdgeShape = shape;
  Pointer::Cursor::overrideController->setOverride(shape, Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
}

void CAnarchyFloatingHyprBar::clearTopEdgeCursor() {
  if (!g_pAnarchyFloatingGlobalState)
    return;
  auto &owner = g_pAnarchyFloatingGlobalState->topEdgeCursorOwner;
  if (owner != this)
    return;

  owner = nullptr;
  m_topEdgeShape.clear();
  Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
}

bool CAnarchyFloatingHyprBar::startTopEdgeResize(Event::SCallbackInfo &info, PHLWINDOW window, const Vector2D &coords) {
  const auto shape = topEdgeShapeAt(window, coords);
  if (shape.empty())
    return false;

  if (Desktop::focusState()->window() != window)
    Desktop::focusState()->fullWindowFocus(window, Desktop::FOCUS_REASON_CLICK);
  Desktop::windowState()->raise(window);

  const auto corner = shape == "top_left_corner"  ? Layout::CORNER_TOPLEFT
                    : shape == "top_right_corner" ? Layout::CORNER_TOPRIGHT
                                                  : Layout::CORNER_TOP;
  g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_RESIZE, corner);

  // The press never reaches Hyprland, so neither does the release: the up
  // handler ends the resize the way it ends a titlebar drag.
  info.cancelled = true;
  m_bCancelledDown = true;
  m_bDraggingThis = true;
  m_bDragPending = false;
  return true;
}

void CAnarchyFloatingHyprBar::handleUpEvent(Event::SCallbackInfo &info) {
  // Only the bar that took the press gets here, and its window can have lost
  // focus by the release, as one minimized from its own button has. The
  // release is still this bar's: left armed, it would swallow the release of
  // a later click in the window, and the app would see the button held down.
  if (m_bCancelledDown)
    info.cancelled = true;

  m_bCancelledDown = false;

  if (m_bDraggingThis) {
    const bool MOVING = !m_bTouchEv && g_layoutManager->dragController()->mode() == MBIND_MOVE;
    g_layoutManager->endDragTarget();
    m_bDraggingThis = false;
    if (m_bTouchEv)
      (void)Config::Actions::floatWindow(Config::Actions::eTogglableAction::TOGGLE_ACTION_DISABLE);
    else if (MOVING)
      keepTitlebarReachable();

    LOG(Log::DEBUG, "[hyprbars] Dragging ended on {:x}", (uintptr_t)m_pWindow.lock().get());
  }

  m_bDragPending = false;
  m_bTouchEv = false;
  m_touchId = 0;
  updateTopEdgeCursor();
}

void CAnarchyFloatingHyprBar::handleMovement() {
  m_lastMouseDown = {};
  const auto window = m_pWindow.lock();
  const auto cursor = g_pInputManager->getMouseCoordsInternal();
  const auto bar = assignedBoxGlobal();
  const auto anchor = std::clamp((cursor.x - bar.x) / std::max(1.0, bar.w), 0.0, 1.0);
  const auto offset = std::clamp(cursor.y - bar.y, 0.0, std::max(0.0, bar.h));
  const bool maximized = Fullscreen::controller()->isFullscreen(window, Fullscreen::FSMODE_MAXIMIZED);
  if (maximized)
    Fullscreen::controller()->setFullscreenMode(window, Fullscreen::FSMODE_NONE);

  if (maximized) {
    auto box = window->layoutTarget()->position();
    const auto reserved = window->getFullWindowReservedArea();
    box.x = cursor.x - box.w * anchor;
    box.y = cursor.y + reserved.topLeft.y - offset;
    g_layoutManager->setTargetGeom(box, window->layoutTarget());
    window->layoutTarget()->warpPositionSize();
  }
  g_layoutManager->beginDragTarget(window->layoutTarget(), MBIND_MOVE);
  m_bDraggingThis = true;
  LOG(Log::DEBUG, "[hyprbars] Dragging initiated on {:x}", (uintptr_t)m_pWindow.lock().get());
  return;
}

void CAnarchyFloatingHyprBar::keepTitlebarReachable() {
  // A window dropped with its titlebar under a top bar or off the screen
  // can't be dragged back, so keep the reserved top (border and titlebar)
  // between the top and bottom of the work area.
  const auto window = m_pWindow.lock();
  if (!validMapped(window) || !window->isFloating())
    return;

  // There is no edge to be lost behind where the view goes to the window.
  const auto endlessTag = g_pAnarchyFloatingGlobalState->config.endlessTag->value();
  if (!endlessTag.empty() && window->m_ruleApplicator->m_tagKeeper.isTagged(endlessTag))
    return;

  auto monitor = State::monitorState()->query().vec(g_pInputManager->getMouseCoordsInternal()).run();
  monitor = monitor ? monitor : window->m_monitor.lock();
  if (!monitor)
    return;

  const auto work = monitor->logicalBoxMinusReserved();
  const auto reserved = window->getFullWindowReservedArea();
  auto box = window->layoutTarget()->position();
  const double top = box.y - reserved.topLeft.y;
  const double reachable = std::clamp(top, work.y, std::max(work.y, work.y + work.h - reserved.topLeft.y));
  if (std::abs(reachable - top) < 0.5)
    return;

  box.y = reachable + reserved.topLeft.y;
  g_layoutManager->setTargetGeom(box, window->layoutTarget());
  LOG(Log::DEBUG, "[hyprbars] Moved {:x} to keep its titlebar reachable", (uintptr_t)window.get());
}

bool CAnarchyFloatingHyprBar::doButtonPress(Config::INTEGER barPadding, Config::INTEGER barButtonPadding, Config::INTEGER barHeight, Vector2D COORDS,
                                            const bool BUTTONSRIGHT) {
  // check if on a button
  const auto BARBUF = Vector2D{(int)assignedBoxGlobal().w, barHeight};
  const auto visibleCount = getVisibleButtonCount(barButtonPadding, barPadding, BARBUF, 1.0f);
  float offset = barPadding;

  for (size_t i = 0; i < visibleCount; ++i) {
    auto &b = buttons()[i];
    Vector2D currentPos = Vector2D{(BUTTONSRIGHT ? BARBUF.x - b.size - offset : offset), (BARBUF.y - b.size) / 2.0}.floor();

    if (VECINRECT(COORDS, currentPos.x, currentPos.y, currentPos.x + b.size, currentPos.y + b.size)) {
      // hit on close
      Config::Supplementary::executor()->spawn(windowCommand(b.cmd, m_pWindow.lock()));
      return true;
    }

    offset += barButtonPadding + b.size;
  }
  return false;
}

void CAnarchyFloatingHyprBar::renderBarTitle(const Vector2D &bufferSize, const float scale) {
  const auto COLORVAL = g_pAnarchyFloatingGlobalState->config.textColor->value();
  const auto SIZE = g_pAnarchyFloatingGlobalState->config.barTextSize->value();
  const auto WEIGHT = g_pAnarchyFloatingGlobalState->config.barTextWeight->value();
  const auto FONT = g_pAnarchyFloatingGlobalState->config.barTextFont->value();
  const auto ALIGN = g_pAnarchyFloatingGlobalState->config.barTextAlign->value();
  const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
  const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();

  float buttonSizes = BARBUTTONPADDING;
  for (auto &b : buttons()) {
    buttonSizes += b.size + BARBUTTONPADDING;
  }

  const int scaledSize = std::round(SIZE * scale);
  const auto scaledButtonsSize = buttonSizes * scale;
  const auto scaledBarPadding = BARPADDING * scale;
  const int paddingTotal = scaledBarPadding * 2 + scaledButtonsSize + (ALIGN != "left" ? scaledButtonsSize : 0) + (iconTexture(scale) ? std::round(iconSpace() * scale) : 0);
  const int maxWidth = std::clamp(static_cast<int>(bufferSize.x - paddingTotal), 0, INT_MAX);

  if (m_szLastTitle.empty() || maxWidth < 1 || scaledSize < 1) {
    m_pTextTex = nullptr;
    return;
  }

  const CHyprColor COLOR = m_bForcedTitleColor.value_or(configColor(COLORVAL));
  m_pTextTex = g_pHyprRenderer->renderText(m_szLastTitle, COLOR, scaledSize, false, FONT, maxWidth, WEIGHT.m_value);
}

// The icon is a little taller than the title's letters and sits a short way
// before them. Both are in logical pixels, and nothing when there is no icon.
float CAnarchyFloatingHyprBar::iconSize() {
  if (m_szIcon.empty())
    return 0;
  const auto HEIGHT = barHeight();
  return std::clamp<float>(HEIGHT - 12, 12, 20);
}

float CAnarchyFloatingHyprBar::iconSpace() {
  const auto SIZE = iconSize();
  return SIZE > 0 ? SIZE + std::round(g_pAnarchyFloatingGlobalState->config.barPadding->value() * 0.6) : 0;
}

// An image as cairo has it, scaled to fit a square of `size` pixels. One that
// isn't square keeps its proportions, centered.
static cairo_surface_t *squared(cairo_surface_t *source, const int size) {
  const int  WIDTH   = cairo_image_surface_get_width(source);
  const int  HEIGHT  = cairo_image_surface_get_height(source);
  const auto SURFACE = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, size, size);
  const auto CAIRO   = cairo_create(SURFACE);
  if (WIDTH > 0 && HEIGHT > 0) {
    const double FIT = std::min(static_cast<double>(size) / WIDTH, static_cast<double>(size) / HEIGHT);
    cairo_translate(CAIRO, (size - WIDTH * FIT) / 2.0, (size - HEIGHT * FIT) / 2.0);
    cairo_scale(CAIRO, FIT, FIT);
    cairo_set_source_surface(CAIRO, source, 0, 0);
    cairo_pattern_set_filter(cairo_get_source(CAIRO), CAIRO_FILTER_GOOD);
    cairo_paint(CAIRO);
  }
  cairo_destroy(CAIRO);
  cairo_surface_flush(SURFACE);
  return SURFACE;
}

// The icon drawn in the theme's colors, or null when it can't be read, which
// leaves the bar to show it as it is.
static cairo_surface_t *matchedIcon(const std::string &file, const IconMatch::STheme &theme, const int size) {
  constexpr int SIDE = IconMatch::SOURCE_SIZE;

  Hyprgraphics::CImage image(file, Vector2D{SIDE, SIDE});
  if (!image.success() || !image.cairoSurface())
    return nullptr;

  const auto SOURCE = squared(image.cairoSurface()->cairo(), SIDE);
  if (cairo_surface_status(SOURCE) != CAIRO_STATUS_SUCCESS) {
    cairo_surface_destroy(SOURCE);
    return nullptr;
  }
  IconMatch::SImage pixels{.size = SIDE, .rgba = std::vector<uint8_t>(4u * SIDE * SIDE)};
  for (int y = 0; y < SIDE; y++) {
    const auto *row = reinterpret_cast<const uint32_t *>(cairo_image_surface_get_data(SOURCE) + y * cairo_image_surface_get_stride(SOURCE));
    for (int x = 0; x < SIDE; x++) {
      const uint32_t ALPHA = row[x] >> 24;
      auto          *to    = &pixels.rgba[4u * (y * SIDE + x)];
      for (int k = 0; ALPHA > 0 && k < 3; k++)
        to[k] = std::min(255u, (((row[x] >> (16 - 8 * k)) & 0xff) * 255 + ALPHA / 2) / ALPHA);
      to[3] = ALPHA;
    }
  }
  cairo_surface_destroy(SOURCE);

  const auto DRAWN = IconMatch::match(pixels, theme, size);
  if (DRAWN.size != size)
    return nullptr;

  const auto SURFACE = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, size, size);
  if (cairo_surface_status(SURFACE) != CAIRO_STATUS_SUCCESS) {
    cairo_surface_destroy(SURFACE);
    return nullptr;
  }
  for (int y = 0; y < size; y++) {
    auto *row = reinterpret_cast<uint32_t *>(cairo_image_surface_get_data(SURFACE) + y * cairo_image_surface_get_stride(SURFACE));
    for (int x = 0; x < size; x++) {
      const auto    *from  = &DRAWN.rgba[4u * (y * size + x)];
      const uint32_t ALPHA = from[3];
      row[x] = ALPHA << 24 | (from[0] * ALPHA + 127) / 255 << 16 | (from[1] * ALPHA + 127) / 255 << 8 | (from[2] * ALPHA + 127) / 255;
    }
  }
  cairo_surface_mark_dirty(SURFACE);
  return SURFACE;
}

// Finds the app's icon again, and answers whether it is another one now.
bool CAnarchyFloatingHyprBar::refreshIcon() {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW)
    return false;
  const std::string CLASS = PWINDOW->metadata().appID();
  const std::string ICON  = g_pAnarchyFloatingGlobalState->config.barAppIcon->value() ? anarchyAppIcon(CLASS) : "";
  if (ICON == m_szIcon && CLASS == m_szIconClass)
    return false;
  m_szIcon      = ICON;
  m_szIconClass = CLASS;
  m_iconTexByScale.clear();
  return true;
}

// The app's name is steadier than a window title, which for a web app is often
// just its domain or the page it is on. Windows no launcher claims keep theirs.
std::string CAnarchyFloatingHyprBar::appName() {
  const auto  PWINDOW = m_pWindow.lock();
  std::string name    = PWINDOW ? anarchyAppName(PWINDOW->metadata().appID()) : "";
  return name.empty() && PWINDOW ? PWINDOW->metadata().title() : name;
}

std::vector<SP<CAnarchyFloatingHyprBar>> CAnarchyFloatingHyprBar::tabs() {
  std::vector<SP<CAnarchyFloatingHyprBar>> found;
  if (!m_tab)
    return found;
  const auto SELF = reinterpret_cast<uintptr_t>(m_pWindow.get());
  for (const auto &[place, windows] : g_pAnarchyFloatingGlobalState->tabs) {
    if (!std::ranges::contains(windows, SELF))
      continue;
    for (const auto WINDOW : windows)
      for (const auto &weak : g_pAnarchyFloatingGlobalState->bars)
        if (const auto BAR = weak.lock(); BAR && reinterpret_cast<uintptr_t>(BAR->m_pWindow.get()) == WINDOW && validMapped(BAR->m_pWindow))
          found.push_back(BAR);
    break;
  }
  return found;
}

// The first few stay put, so a tab is where it was. The one in use takes the last
// spot if it isn't among them.
void CAnarchyFloatingHyprBar::fitTabs(std::vector<SP<CAnarchyFloatingHyprBar>> &shown, std::vector<SP<CAnarchyFloatingHyprBar>> &hidden) {
  constexpr size_t MOST_TABS = 4;
  if (shown.size() <= MOST_TABS)
    return;
  const auto SELF = std::ranges::find_if(shown, [this](const auto &bar) { return bar.get() == this; });
  if (SELF != shown.end() && SELF - shown.begin() >= static_cast<ptrdiff_t>(MOST_TABS))
    std::rotate(shown.begin() + MOST_TABS - 1, SELF, SELF + 1);
  hidden.assign(shown.begin() + MOST_TABS, shown.end());
  shown.resize(MOST_TABS);
}

// A tab for each window that shares this one's place, all as wide, with this
// one's raised, and a count of those there is no room for. Two of the same app
// go by their titles instead of its name.
void CAnarchyFloatingHyprBar::renderTabs(Render::CRenderContext &ctx, const CBox &barBox, const float scale, const float a) {
  auto TABS = tabs();
  if (TABS.empty())
    return;
  std::vector<SP<CAnarchyFloatingHyprBar>> hidden;
  fitTabs(TABS, hidden);
  renderMore(ctx, hidden, barBox, scale, a);

  const auto  &CONFIG  = g_pAnarchyFloatingGlobalState->config;
  const auto   COLOR   = m_bForcedTitleColor.value_or(configColor(CONFIG.textColor->value()));
  const int    SIZE    = std::round(CONFIG.barTextSize->value() * scale);
  const double PADDING = std::round(CONFIG.barPadding->value() * scale);
  const double WIDTH   = (barBox.w - m_moreWidth * scale) / TABS.size();
  const double INSET   = std::round(3 * scale);
  // A window still growing open has no room for them yet, and Hyprland aborts on
  // a box less than nothing wide.
  if (WIDTH < std::max(PADDING, INSET) * 2 + 1 || barBox.h <= INSET * 2)
    return;

  std::map<std::string, int> count;
  for (const auto &TAB : TABS)
    count[TAB->appName()]++;
  if (m_bTitleColorChanged || m_tabTex.size() > TABS.size() * 4)
    m_tabTex.clear();

  for (size_t i = 0; i < TABS.size(); i++) {
    const auto &TAB    = TABS[i];
    const bool  MINE   = TAB.get() == this;
    const float ALPHA  = MINE ? a : a * 0.6F;
    const CBox  CELL   = {std::round(barBox.x + i * WIDTH), barBox.y, std::round(WIDTH), barBox.h};
    if (MINE) {
      auto raised = COLOR;
      raised.a    = 0.14F * a;
      g_pHyprOpenGL->renderRect(ctx, CBox{CELL.x + INSET, CELL.y + INSET, CELL.w - 2 * INSET, CELL.h - 2 * INSET}, raised, {.round = static_cast<int>(std::round(5 * scale))});
    }

    double x = CELL.x + PADDING;
    TAB->refreshIcon();
    if (const auto ICON = TAB->iconTexture(scale); ICON && ICON->m_size.x + PADDING < CELL.w) {
      CBox iconBox = {x, CELL.y + std::round((CELL.h - ICON->m_size.y) / 2.0), ICON->m_size.x, ICON->m_size.y};
      g_pHyprOpenGL->renderTexture(ctx, ICON, iconBox, {.a = ALPHA});
      x += ICON->m_size.x + std::round(PADDING * 0.6);
    }

    std::string name = TAB->appName();
    if (count[name] > 1)
      name = TAB->m_pWindow->metadata().title();
    const int ROOM = CELL.x + CELL.w - PADDING - x;
    if (name.empty() || ROOM < 2 * SIZE)
      continue;
    auto &tex = m_tabTex[std::format("{} {} {}", ROOM, SIZE, name)];
    if (!tex || tex->m_texID == 0)
      tex = g_pHyprRenderer->renderText(name, COLOR, SIZE, false, CONFIG.barTextFont->value(), ROOM);
    if (!tex)
      continue;
    CBox textBox = {x, CELL.y + std::round((CELL.h - tex->m_size.y) / 2.0), tex->m_size.x, tex->m_size.y};
    g_pHyprOpenGL->renderTexture(ctx, tex, textBox, {.a = ALPHA});
  }
}

// The cards behind the last one in sight.
std::vector<SP<CAnarchyFloatingHyprBar>> CAnarchyFloatingHyprBar::coveredCards() {
  std::vector<SP<CAnarchyFloatingHyprBar>> covered;
  const auto PWINDOW = m_pWindow.lock();
  if (!m_more || !PWINDOW)
    return covered;
  for (const auto &weak : g_pAnarchyFloatingGlobalState->bars) {
    const auto BAR = weak.lock();
    if (BAR && BAR->m_covered && validMapped(BAR->m_pWindow) && BAR->m_pWindow->m_workspace == PWINDOW->m_workspace)
      covered.push_back(BAR);
  }
  return covered;
}

// At the end of the bar: the icons of the apps with no bar or tab in sight, each
// app once, and how many windows they are.
void CAnarchyFloatingHyprBar::renderMore(Render::CRenderContext &ctx, const std::vector<SP<CAnarchyFloatingHyprBar>> &hidden, const CBox &barBox, const float scale, const float a) {
  constexpr size_t MOST_ICONS = 6;

  m_moreWidth = 0;
  const int                                count = hidden.size();
  std::vector<SP<Render::ITexture>>        icons;
  std::vector<std::string>                 seen;
  for (const auto &BAR : hidden) {
    BAR->refreshIcon();
    if (icons.size() >= MOST_ICONS || std::ranges::contains(seen, BAR->m_szIcon))
      continue;
    seen.push_back(BAR->m_szIcon);
    if (const auto ICON = BAR->iconTexture(scale))
      icons.push_back(ICON);
  }
  if (count == 0)
    return;

  const auto &CONFIG = g_pAnarchyFloatingGlobalState->config;
  const int   SIZE   = std::round(CONFIG.barTextSize->value() * scale);
  if (!m_moreTex || m_moreTex->m_texID == 0 || m_moreCount != count || m_moreSize != SIZE || m_bTitleColorChanged) {
    m_moreTex   = g_pHyprRenderer->renderText(std::format("{} more", count), m_bForcedTitleColor.value_or(configColor(CONFIG.textColor->value())), SIZE, false,
                                              CONFIG.barTextFont->value());
    m_moreCount = count;
    m_moreSize  = SIZE;
  }
  if (!m_moreTex)
    return;

  const double PADDING = CONFIG.barPadding->value() * scale;
  const double GAP     = std::round(PADDING * 0.6);
  double       x       = barBox.x + barBox.w - PADDING - m_moreTex->m_size.x;
  CBox         textBox = {x, barBox.y + std::round((barBox.h - m_moreTex->m_size.y) / 2.0), m_moreTex->m_size.x, m_moreTex->m_size.y};
  g_pHyprOpenGL->renderTexture(ctx, m_moreTex, textBox, {.a = a});
  for (const auto &ICON : icons | std::views::reverse) {
    x -= GAP + ICON->m_size.x;
    CBox iconBox = {x, barBox.y + std::round((barBox.h - ICON->m_size.y) / 2.0), ICON->m_size.x, ICON->m_size.y};
    g_pHyprOpenGL->renderTexture(ctx, ICON, iconBox, {.a = a});
  }
  m_moreWidth = (barBox.x + barBox.w - x + PADDING) / scale;
}

SP<Render::ITexture> CAnarchyFloatingHyprBar::iconTexture(const float scale) {
  if (m_szIcon.empty())
    return nullptr;

  const auto [slot, fresh] = m_iconTexByScale.try_emplace(static_cast<int>(std::round(scale * 100)));
  // One that failed is left empty; one lost with its context is drawn again.
  if (!fresh && (!slot->second || slot->second->m_texID != 0))
    return slot->second;

  // An SVG is drawn at the size it will show. Any other image loads at its own
  // size, often 256px, and the GPU shrinking that tenfold samples it without
  // filtering into jagged edges, so cairo scales it down first.
  const double PX = std::round(iconSize() * scale);
  if (PX < 1)
    return nullptr;
  if (const auto THEME = anarchyAppIconTheme(m_szIconClass)) {
    if (const auto MATCHED = matchedIcon(m_szIcon, *THEME, PX)) {
      slot->second = g_pHyprRenderer->createTexture(MATCHED);
      cairo_surface_destroy(MATCHED);
      return slot->second;
    }
  }
  Hyprgraphics::CImage image(m_szIcon, Vector2D{PX, PX});
  if (!image.success() || !image.cairoSurface())
    return slot->second;

  const auto SOURCE = image.cairoSurface()->cairo();
  const int  WIDTH  = cairo_image_surface_get_width(SOURCE);
  const int  HEIGHT = cairo_image_surface_get_height(SOURCE);
  if (WIDTH <= 0 || HEIGHT <= 0)
    return nullptr;
  if (WIDTH == PX && HEIGHT == PX) {
    slot->second = g_pHyprRenderer->createTexture(SOURCE);
    return slot->second;
  }

  const auto SCALED = squared(SOURCE, PX);
  slot->second = g_pHyprRenderer->createTexture(SCALED);
  cairo_surface_destroy(SCALED);
  return slot->second;
}

// Draws a button's icon when its shape is one the plugin knows, and nothing
// otherwise, which leaves the button to its icon text. Glyphs come from
// whichever font has them, so a set of them never quite shares a box, a
// baseline or a stroke. Drawn, they all sit in one frame with one stroke, laid
// out in whole physical pixels: a tenth of the button for the stroke, half of
// it for the frame.
static SP<Render::ITexture> drawButtonShape(const std::string &shape, const CHyprColor &color, const float buttonSize, const float scale) {
  const bool MINIMIZE = shape == "minimize", MAXIMIZE = shape == "maximize", TILE = shape == "tile", CLOSE = shape == "close";
  if (!MINIMIZE && !MAXIMIZE && !TILE && !CLOSE)
    return nullptr;

  const int SIZE   = std::max(1, static_cast<int>(std::round(buttonSize * scale)));
  const int STROKE = std::max(1, static_cast<int>(std::round(buttonSize * scale / 20.0)));
  int       frame  = std::max(STROKE * 3, static_cast<int>(std::round(buttonSize * scale / 2.0)));
  // The lines through the middle only land on whole pixels in a frame as odd
  // or as even as the stroke.
  if ((frame - STROKE) % 2 != 0)
    frame++;
  const double ORIGIN = std::floor((SIZE - frame) / 2.0);
  const double MIDDLE = ORIGIN + frame / 2.0;

  const auto SURFACE = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, SIZE, SIZE);
  const auto CAIRO   = cairo_create(SURFACE);
  cairo_set_source_rgba(CAIRO, color.r, color.g, color.b, color.a);
  cairo_set_line_width(CAIRO, STROKE);

  if (MINIMIZE) {
    cairo_rectangle(CAIRO, ORIGIN, MIDDLE - STROKE / 2.0, frame, STROKE);
    cairo_fill(CAIRO);
  } else if (CLOSE) {
    // Diagonals reach further than a square's sides look to, so the cross is
    // drawn a stroke short of the frame all round.
    const double FROM = ORIGIN + STROKE, TO = ORIGIN + frame - STROKE;
    cairo_set_line_cap(CAIRO, CAIRO_LINE_CAP_SQUARE);
    cairo_move_to(CAIRO, FROM, FROM);
    cairo_line_to(CAIRO, TO, TO);
    cairo_move_to(CAIRO, TO, FROM);
    cairo_line_to(CAIRO, FROM, TO);
    cairo_stroke(CAIRO);
  } else {
    cairo_rectangle(CAIRO, ORIGIN + STROKE / 2.0, ORIGIN + STROKE / 2.0, frame - STROKE, frame - STROKE);
    cairo_stroke(CAIRO);
    if (TILE) {
      // A master pane on the left and two stacked on the right.
      cairo_rectangle(CAIRO, MIDDLE - STROKE / 2.0, ORIGIN, STROKE, frame);
      cairo_rectangle(CAIRO, MIDDLE, MIDDLE - STROKE / 2.0, frame / 2.0, STROKE);
      cairo_fill(CAIRO);
    }
  }

  cairo_destroy(CAIRO);
  cairo_surface_flush(SURFACE);
  const auto TEXTURE = g_pHyprRenderer->createTexture(SURFACE);
  cairo_surface_destroy(SURFACE);
  return TEXTURE;
}

size_t CAnarchyFloatingHyprBar::getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D &bufferSize,
                                                      const float scale) {
  float availableSpace = bufferSize.x - barPadding * scale * 2;
  size_t count = 0;

  for (const auto &button : buttons()) {
    const float buttonSpace = (std::max(0.0f, button.size) + barButtonPadding) * scale;
    if (availableSpace >= buttonSpace) {
      count++;
      availableSpace -= buttonSpace;
    } else
      break;
  }

  return count;
}

void CAnarchyFloatingHyprBar::renderBarButtons(Render::CRenderContext &ctx, CBox *barBox, const float scale, const float a) {
  const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();
  const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
  const auto ALIGNBUTTONS = g_pAnarchyFloatingGlobalState->config.barButtonsAlignment->value();
  const auto INACTIVECOLOR = g_pAnarchyFloatingGlobalState->config.inactiveButtonColor->value();
  const auto BUTTONROUNDING = g_pAnarchyFloatingGlobalState->config.buttonRounding->value();
  const auto BUTTONBORDERSIZE = g_pAnarchyFloatingGlobalState->config.buttonBorderSize->value();
  const auto BUTTONBORDERCOLOR = g_pAnarchyFloatingGlobalState->config.buttonBorderColor->value();

  const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";
  const auto visibleCount = getVisibleButtonCount(BARBUTTONPADDING, BARPADDING, Vector2D{(int)assignedBoxGlobal().w, 0}, 1.0f);

  float offset = BARPADDING * scale;
  for (size_t i = 0; i < visibleCount; ++i) {
    auto &button = buttons()[i];
    const auto scaledButtonSize = button.size * scale;
    const auto scaledButtonsPad = BARBUTTONPADDING * scale;

    CBox buttonBox = {barBox->x + (BUTTONSRIGHT ? barBox->w - offset - scaledButtonSize : offset), barBox->y + (barBox->h - scaledButtonSize) / 2.0,
                      scaledButtonSize, scaledButtonSize};
    buttonBox.round();

    if (buttonBox.w < 1 || buttonBox.h < 1) {
      offset += scaledButtonsPad + std::max(0.0f, scaledButtonSize);
      continue;
    }

    auto color = button.bgcol;

    if (INACTIVECOLOR > 0)
      color = m_bWindowHasFocus ? color : configColor(INACTIVECOLOR);

    color.a *= a;

    const int maxRounding = std::max(0, static_cast<int>(std::round(scaledButtonSize / 2.0)));
    const int rounding = BUTTONROUNDING < 0 ? maxRounding : std::clamp(static_cast<int>(std::round(BUTTONROUNDING * scale)), 0, maxRounding);
    const int borderSize = std::clamp(static_cast<int>(std::round(BUTTONBORDERSIZE * scale)), 0, maxRounding);

    if (borderSize > 0) {
      auto borderColor = configColor(BUTTONBORDERCOLOR);
      borderColor.a *= a;
      g_pHyprOpenGL->renderRect(ctx, buttonBox, borderColor, {.round = rounding});
      auto face = buttonBox.copy().expand(-borderSize);
      if (face.w > 0 && face.h > 0)
        g_pHyprOpenGL->renderRect(ctx, face, color, {.round = std::max(0, rounding - borderSize)});
    } else
      g_pHyprOpenGL->renderRect(ctx, buttonBox, color, {.round = rounding});

    // A hovered button lifts its face in its own icon color, which follows any theme.
    if (i < 32 && (m_iButtonHoverState & (1u << i))) {
      auto hover = button.userfg ? button.fgcol : (button.bgcol.r + button.bgcol.g + button.bgcol.b < 1) ? CHyprColor(0xFFFFFFFF) : CHyprColor(0xFF000000);
      hover.a = 0.18 * a;
      g_pHyprOpenGL->renderRect(ctx, buttonBox, hover, {.round = rounding});
    }

    offset += scaledButtonsPad + scaledButtonSize;
  }
}

void CAnarchyFloatingHyprBar::renderBarButtonsText(Render::CRenderContext &ctx, CBox *barBox, const float scale, const float a) {
  const auto HEIGHT = barHeight();
  const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();
  const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
  const auto ALIGNBUTTONS = g_pAnarchyFloatingGlobalState->config.barButtonsAlignment->value();
  const auto ICONONHOVER = g_pAnarchyFloatingGlobalState->config.iconOnHover->value();

  const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";
  const auto BARBUF = Vector2D{(int)assignedBoxGlobal().w, HEIGHT};
  const auto visibleCount = getVisibleButtonCount(BARBUTTONPADDING, BARPADDING, BARBUF, 1.0f);
  const auto COORDS = cursorRelativeToBar();
  const bool HOVERVALID = inputIsValid();

  float offset = BARPADDING * scale;
  float noScaleOffset = BARPADDING;

  for (size_t i = 0; i < visibleCount; ++i) {
    auto &button = buttons()[i];
    const auto scaledButtonSize = button.size * scale;
    const auto scaledButtonsPad = BARBUTTONPADDING * scale;

    // check if hovering here
    Vector2D currentPos =
        Vector2D{(BUTTONSRIGHT ? BARBUF.x - button.size - noScaleOffset : noScaleOffset), (BARBUF.y - button.size) / 2.0}.floor();
    bool hovering = HOVERVALID && VECINRECT(COORDS, currentPos.x, currentPos.y, currentPos.x + button.size, currentPos.y + button.size);
    noScaleOffset += BARBUTTONPADDING + button.size;

    auto &iconTex = button.iconTex[static_cast<int>(std::round(scale * 100))];
    if ((!iconTex || iconTex->m_texID == 0) && (!button.icon.empty() || !button.shape.empty())) {
      // render icon
      auto fgcol = button.userfg ? button.fgcol : (button.bgcol.r + button.bgcol.g + button.bgcol.b < 1) ? CHyprColor(0xFFFFFFFF) : CHyprColor(0xFF000000);

      iconTex = drawButtonShape(button.shape, fgcol, button.size, scale);
      const int iconFontSize = static_cast<int>(std::round(button.size * 0.62 * scale));
      if (!iconTex && !button.icon.empty() && iconFontSize >= 1 && scaledButtonSize >= 1)
        iconTex = g_pHyprRenderer->renderText(button.icon, fgcol, iconFontSize, false, "sans", static_cast<int>(std::round(scaledButtonSize)));
    }

    if (iconTex && iconTex->m_texID != 0) {
      const auto iconX =
          barBox->x + (BUTTONSRIGHT ? barBox->width - offset - scaledButtonSize / 2.0 : offset + scaledButtonSize / 2.0) - iconTex->m_size.x / 2.0;
      const auto iconY = barBox->y + barBox->height / 2.0 - iconTex->m_size.y / 2.0;
      CBox pos = {iconX, iconY, iconTex->m_size.x, iconTex->m_size.y};
      pos.round(); // snap to whole pixels, otherwise the icon is sampled at a half-pixel offset and blurs (hyprwm/hyprland-plugins#711)

      if (!ICONONHOVER || (ICONONHOVER && m_iButtonHoverState > 0))
        g_pHyprOpenGL->renderTexture(ctx, iconTex, pos, {.a = a});
    }
    offset += scaledButtonsPad + scaledButtonSize;

    if (i < 32) {
      bool currentBit = (m_iButtonHoverState & (1u << i)) != 0;
      if (hovering != currentBit) {
        m_iButtonHoverState ^= (1u << i);
        // damage to get rid of some artifacts when icons are "hidden"
        damageEntire();
      }
    }
  }
}

void CAnarchyFloatingHyprBar::draw(Render::CRenderContext &ctx, PHLMONITOR pMonitor, const float &a, const Render::SWindowRenderPresentation &presentation) {
  const auto ENABLED = g_pAnarchyFloatingGlobalState->config.enabled->value();

  if (m_bLastEnabledState != ENABLED) {
    m_bLastEnabledState = ENABLED;
    if (!ENABLED)
      clearTopEdgeCursor();
    g_pDecorationPositioner->repositionDeco(this);
  }

  // A window changes its mind about decorations without telling the rules,
  // as a browser does when its title bar setting is flipped.
  if (m_bFollowsDecorationMode && validMapped(m_pWindow) && anarchyWantsServerDecorations(m_pWindow.lock()) != m_bWantsServerDecorations) {
    updateRules();
    damageEntire();
  }

  if (m_hidden || !validMapped(m_pWindow) || !ENABLED)
    return;

  const auto PWINDOW = m_pWindow.lock();

  if (!PWINDOW->m_ruleApplicator->decorate().valueOrDefault())
    return;

  auto data = CAnarchyFloatingBarPassElement::SBarData{m_self, a};
  Render::IHyprRenderer::addPassElement(ctx, makeUnique<CAnarchyFloatingBarPassElement>(data));
}

void CAnarchyFloatingHyprBar::renderPass(Render::CRenderContext &ctx, PHLMONITOR pMonitor, const float &a) {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW || !pMonitor)
    return;

  static auto PENABLEBLURGLOBAL = CConfigValue<Config::BOOL>("decoration:blur:enabled");
  const auto BARCOLOR = g_pAnarchyFloatingGlobalState->config.barColor->value();
  const auto HEIGHT = barHeight();
  const auto PRECEDENCE = g_pAnarchyFloatingGlobalState->config.barPrecedenceOverBorder->value();
  const auto ALIGNBUTTONS = g_pAnarchyFloatingGlobalState->config.barButtonsAlignment->value();
  const bool ENABLETITLE = m_card || g_pAnarchyFloatingGlobalState->config.barTitleEnabled->value();
  const auto ENABLEBLUR = g_pAnarchyFloatingGlobalState->config.barBlur->value();
  const auto INACTIVECOLOR = g_pAnarchyFloatingGlobalState->config.inactiveButtonColor->value();

  if (INACTIVECOLOR > 0) {
    bool currentWindowFocus = PWINDOW == Desktop::focusState()->window();
    m_bWindowHasFocus = currentWindowFocus;
  }

  const auto INACTIVEBAR = g_pAnarchyFloatingGlobalState->config.inactiveBarColor->value();
  const auto baseColor = PWINDOW != Desktop::focusState()->window() && INACTIVEBAR != 0 ? INACTIVEBAR : BARCOLOR;
  const CHyprColor DEST_COLOR = m_bForcedBarColor.value_or(configColor(baseColor));
  if (DEST_COLOR != m_cRealBarColor->goal())
    *m_cRealBarColor = DEST_COLOR;

  CHyprColor color = m_cRealBarColor->value();

  color.a *= a;
  const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";
  const bool SHOULDBLUR = ENABLEBLUR && *PENABLEBLURGLOBAL && !ctx.m_renderingSnapshot && color.a < 1.F;

  if (HEIGHT < 1) {
    if (m_iLastHeight != HEIGHT) {
      g_pDecorationPositioner->repositionDeco(this);
      PWINDOW->layoutTarget()->recalc();
      m_iLastHeight = HEIGHT;
    }
    return;
  }

  const auto PWORKSPACE = PWINDOW->m_workspace;
  const auto WORKSPACEOFFSET = PWORKSPACE && !(PWINDOW->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();

  const auto ROUNDING = PWINDOW->presentation().rounding() + (PRECEDENCE ? 0 : PWINDOW->presentation().borderSize());

  const auto scaledRounding = ROUNDING > 0 ? ROUNDING * pMonitor->m_scale - 2 /* idk why but otherwise it looks bad due to the gaps */ : 0;

  m_seExtents = {{0, HEIGHT}, {}};

  const auto DECOBOX = assignedBoxGlobal();

  const auto BARBUF = DECOBOX.size() * pMonitor->m_scale;

  CBox titleBarBox = {DECOBOX.x - pMonitor->m_position.x, DECOBOX.y - pMonitor->m_position.y, DECOBOX.w,
                      DECOBOX.h + ROUNDING * 3 /* to fill the bottom cuz we can't disable rounding there */};

  titleBarBox.translate(PWINDOW->presentation().floatingOffset()).scale(pMonitor->m_scale).round();

  if (titleBarBox.w < 1 || titleBarBox.h < 1)
    return;

  CBox windowBox;
  if (ROUNDING) {
    // the +1 is a shit garbage temp fix until renderRect supports an alpha matte
    windowBox = {PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT).x + PWINDOW->presentation().floatingOffset().x - pMonitor->m_position.x + 1,
                 PWINDOW->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT).y + PWINDOW->presentation().floatingOffset().y - pMonitor->m_position.y + 1,
                 PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT).x - 2, PWINDOW->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT).y - 2};

    if (windowBox.w < 1 || windowBox.h < 1)
      return;
  }

  // Hyprland's blur pass disables GL_STENCIL_TEST without restoring it, so
  // blur the backdrop before building the stencil that cuts out the window.
  CBox blurBox = titleBarBox;
  ctx.m_data.renderModif.applyToBox(blurBox);
  CRegion blurDamage;
  SP<Render::ITexture> blurredBG;
  if (SHOULDBLUR && ROUNDING && !ctx.m_data.damage.empty()) {
    blurDamage = ctx.m_data.damage;
    blurDamage.intersect(blurBox);
    if (!blurDamage.empty()) {
      std::optional<Render::SBlurShape> shape;
      if (std::abs(blurBox.rot) < 0.0001F)
        shape = Render::SBlurShape{
            .box           = blurBox,
            .radius        = std::clamp(static_cast<float>(scaledRounding), 0.F, static_cast<float>(std::min(blurBox.w, blurBox.h)) * 0.5F),
            .roundingPower = PWINDOW->presentation().roundingPower(),
        };
      if (const auto blurredFB = g_pHyprRenderer->blurMainFramebuffer(ctx, a, blurDamage, {.patternBox = blurBox, .shape = shape}))
        blurredBG = blurredFB->getTexture();
    }
  }

  // Roam draws the windows elsewhere and smaller, which the clip isn't told of.
  CBox clip = titleBarBox;
  ctx.m_data.renderModif.applyToBox(clip);
  g_pHyprOpenGL->scissor(ctx, clip.round());

  if (ROUNDING) {
    // Hyprland's stencil pass for blurred surfaces that discard by alpha leaves
    // the write mask at 0, and a masked clear clears nothing: the bar would be
    // cut by whatever stencil that pass left behind.
    glStencilMask(0xFF);
    glClearStencil(0);
    glClear(GL_STENCIL_BUFFER_BIT);

    g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, true);

    glStencilFunc(GL_ALWAYS, 1, -1);
    glStencilOp(GL_KEEP, GL_KEEP, GL_REPLACE);

    glColorMask(GL_FALSE, GL_FALSE, GL_FALSE, GL_FALSE);

    windowBox.translate(WORKSPACEOFFSET).scale(pMonitor->m_scale).round();
    g_pHyprOpenGL->renderRect(ctx, windowBox, CHyprColor(0, 0, 0, 0), {.round = static_cast<int>(scaledRounding), .roundingPower = PWINDOW->presentation().roundingPower()});
    glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);

    glStencilFunc(GL_NOTEQUAL, 1, -1);
    glStencilOp(GL_KEEP, GL_KEEP, GL_KEEP);
  }

  if (blurredBG && blurredBG->m_size.x > 0 && blurredBG->m_size.y > 0) {
    const auto savedRenderModif = ctx.m_data.renderModif;
    ctx.m_data.renderModif = {};
    const Vector2D uvTL = blurBox.pos() / blurredBG->m_size;
    const Vector2D uvBR = (blurBox.pos() + blurBox.size()) / blurredBG->m_size;
    g_pHyprOpenGL->renderTexture(ctx, blurredBG, blurBox,
                                 {
                                     .damage                      = &blurDamage,
                                     .a                           = a,
                                     .round                       = static_cast<int>(scaledRounding),
                                     .roundingPower               = PWINDOW->presentation().roundingPower(),
                                     .allowCustomUV               = true,
                                     .allowDim                    = false,
                                     .noAA                        = false,
                                     .primarySurfaceUVTopLeft     = uvTL,
                                     .primarySurfaceUVBottomRight = uvBR,
                                 });
    ctx.m_data.renderModif = savedRenderModif;
  }

  g_pHyprOpenGL->renderRect(ctx, titleBarBox, color,
                            {.round = static_cast<int>(scaledRounding), .roundingPower = PWINDOW->presentation().roundingPower(), .blur = SHOULDBLUR && !ROUNDING, .blurA = a});

  // The icon and title are rendered at the monitor's scale. A window dragged
  // between monitors of different scales is drawn on each, so one texture is
  // kept per scale; otherwise it shows at the other monitor's size.
  // The icon takes room from the title, so one coming or going redraws it.
  const bool ICONCHANGED = refreshIcon();
  const auto ICONTEX = iconTexture(pMonitor->m_scale);

  if (ENABLETITLE) {
    const std::string title = appName();
    if (m_szLastTitle != title || m_bWindowSizeChanged || m_bTitleColorChanged || ICONCHANGED)
      m_titleTexByScale.clear();
    m_szLastTitle = title;
    auto &tex = m_titleTexByScale[static_cast<int>(std::round(pMonitor->m_scale * 100))];
    if (!tex || tex->m_texID == 0) {
      renderBarTitle(BARBUF, pMonitor->m_scale);
      tex = m_pTextTex;
    }
    m_pTextTex = tex;
  } else {
    m_pTextTex = nullptr;
    m_titleTexByScale.clear();
  }

  if (ROUNDING) {
    // cleanup stencil
    glClearStencil(0);
    glClear(GL_STENCIL_BUFFER_BIT);
    g_pHyprOpenGL->setCapStatus(GL_STENCIL_TEST, false);
    glStencilMask(-1);
    glStencilFunc(GL_ALWAYS, 1, 0xFF);
  }

  CBox textBox = {titleBarBox.x, titleBarBox.y, BARBUF.x, BARBUF.y};
  const bool SHOWTABS = !tabs().empty();
  const bool SHOWTITLE = ENABLETITLE && m_pTextTex;
  if (SHOWTABS)
    renderTabs(ctx, textBox, pMonitor->m_scale, a);
  else if (SHOWTITLE || ICONTEX) {
    const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
    const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();
    const auto ALIGN = g_pAnarchyFloatingGlobalState->config.barTextAlign->value();

    float buttonSizes = BARBUTTONPADDING;
    for (auto &b : buttons()) {
      buttonSizes += b.size + BARBUTTONPADDING;
    }

    const auto scaledBorderSize = PWINDOW->presentation().borderSize() * pMonitor->m_scale;
    const auto scaledButtonsSize = buttonSizes * pMonitor->m_scale;
    const auto scaledBarPadding = BARPADDING * pMonitor->m_scale;
    const auto scaledIconSize = ICONTEX ? std::round(iconSize() * pMonitor->m_scale) : 0.0;
    const auto scaledIconSpace = ICONTEX ? std::round(iconSpace() * pMonitor->m_scale) : 0.0;
    // The icon and the title are placed as one: left with the icon first, or
    // centered together. With the title off, the icon sits on its own.
    const auto groupWidth = SHOWTITLE ? (m_pTextTex->m_size.x + scaledIconSpace) : scaledIconSize;
    const auto groupOffset = ALIGN == "left" ? std::round(scaledBarPadding + (BUTTONSRIGHT ? 0 : scaledButtonsSize))
                                             : std::round((BARBUF.x - scaledBorderSize) / 2.0 - groupWidth / 2.0);

    if (ICONTEX) {
      const auto availableWidth = BARBUF.x - scaledBarPadding * 2 - scaledButtonsSize - (ALIGN != "left" ? scaledButtonsSize : 0);
      if (availableWidth >= scaledIconSize) {
        CBox iconBox = {textBox.x + groupOffset, textBox.y + std::round((BARBUF.y - scaledIconSize) / 2.0), scaledIconSize, scaledIconSize};
        g_pHyprOpenGL->renderTexture(ctx, ICONTEX, iconBox, {.a = a});
      }
    }

    if (SHOWTITLE) {
      const auto xOffset = groupOffset + scaledIconSpace;
      const auto yOffset = std::round((BARBUF.y - m_pTextTex->m_size.y) / 2.0);
      CBox titleBox = {textBox.x + xOffset, textBox.y + yOffset, m_pTextTex->m_size.x, m_pTextTex->m_size.y};
      g_pHyprOpenGL->renderTexture(ctx, m_pTextTex, titleBox, {.a = a});
    }
  }

  if (!SHOWTABS)
    renderMore(ctx, coveredCards(), textBox, pMonitor->m_scale, a);
  renderBarButtons(ctx, &textBox, pMonitor->m_scale, a);

  g_pHyprOpenGL->scissor(ctx, nullptr);

  renderBarButtonsText(ctx, &textBox, pMonitor->m_scale, a);

  m_bWindowSizeChanged = false;
  m_bTitleColorChanged = false;

  // dynamic updates change the extents
  if (m_iLastHeight != HEIGHT) {
    if (m_iLastHeight != 0) {
      m_iconTexByScale.clear();
      m_titleTexByScale.clear();
    }
    g_pDecorationPositioner->repositionDeco(this);
    PWINDOW->layoutTarget()->recalc();
    m_iLastHeight = HEIGHT;
  }
}

eDecorationType CAnarchyFloatingHyprBar::getDecorationType() { return DECORATION_CUSTOM; }

void CAnarchyFloatingHyprBar::updateWindow(PHLWINDOW pWindow) {
  updateRules();
  damageEntire();
}

void CAnarchyFloatingHyprBar::onIconsChanged() {
  m_iconTexByScale.clear();
  if (!m_hidden)
    damageEntire();
}

void CAnarchyFloatingHyprBar::onConfigReloaded() {
  m_bTitleColorChanged = true;
  m_pTextTex = nullptr;
  m_titleTexByScale.clear();
  m_iconTexByScale.clear();

  g_pDecorationPositioner->repositionDeco(this);

  // Bars start disabled, so the reload that enables them has to make room for
  // them, as a change in m_hidden does.
  const auto ENABLED = g_pAnarchyFloatingGlobalState->config.enabled->value();
  if (!ENABLED)
    clearTopEdgeCursor();
  if (m_bLastEnabledState != ENABLED) {
    m_bLastEnabledState = ENABLED;
    if (const auto PWINDOW = m_pWindow.lock(); PWINDOW)
      if (const auto monitor = PWINDOW->m_monitor.lock())
        monitor->m_scheduledRecalc = true;
  }

  damageEntire();
}

void CAnarchyFloatingHyprBar::damageEntire() { g_pHyprRenderer->damageBox(assignedBoxGlobal()); }

Vector2D CAnarchyFloatingHyprBar::cursorRelativeToBar() { return g_pInputManager->getMouseCoordsInternal() - assignedBoxGlobal().pos(); }

eDecorationLayer CAnarchyFloatingHyprBar::getDecorationLayer() { return DECORATION_LAYER_UNDER; }

uint64_t CAnarchyFloatingHyprBar::getDecorationFlags() {
  return DECORATION_ALLOWS_MOUSE_INPUT | (g_pAnarchyFloatingGlobalState->config.barPartOfWindow->value() ? DECORATION_PART_OF_MAIN_WINDOW : 0);
}

CBox CAnarchyFloatingHyprBar::assignedBoxGlobal() {
  if (!validMapped(m_pWindow))
    return {};

  CBox box = m_bAssignedBox;
  box.translate(g_pDecorationPositioner->getEdgeDefinedPoint(DECORATION_EDGE_TOP, m_pWindow.lock()));

  const auto PWORKSPACE = m_pWindow->m_workspace;
  const auto WORKSPACEOFFSET = PWORKSPACE && !(m_pWindow->m_state & Desktop::View::WINDOW_STATE_PINNED) ? PWORKSPACE->m_renderOffset->value() : Vector2D();

  return box.translate(WORKSPACEOFFSET);
}

PHLWINDOW CAnarchyFloatingHyprBar::getOwner() { return m_pWindow.lock(); }

void CAnarchyFloatingHyprBar::updateRules() {
  const auto PWINDOW = m_pWindow.lock();
  if (!PWINDOW)
    return;
  auto prevHidden = m_hidden;
  auto prevCard = m_card;
  auto prevForcedTitleColor = m_bForcedTitleColor;

  m_bForcedBarColor = std::nullopt;
  m_bForcedTitleColor = std::nullopt;
  m_hidden = false;

  // no_bar hides the bar outright, or with "csd" only while the window draws
  // its own decorations, so one that asks to be decorated gets a bar.
  m_bFollowsDecorationMode = false;
  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pAnarchyFloatingGlobalState->nobarRuleIdx)) {
    const auto &NOBAR = PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pAnarchyFloatingGlobalState->nobarRuleIdx)->effect;
    m_bFollowsDecorationMode = NOBAR == "csd";
    m_bWantsServerDecorations = m_bFollowsDecorationMode && anarchyWantsServerDecorations(PWINDOW);
    m_hidden = m_bFollowsDecorationMode ? !m_bWantsServerDecorations : truthy(NOBAR);
  }
  const auto workspaceTag = g_pAnarchyFloatingGlobalState->config.workspaceTag->value();
  if (!workspaceTag.empty())
    m_hidden = m_hidden || !PWINDOW->isFloating() || !PWINDOW->m_ruleApplicator->m_tagKeeper.isTagged(workspaceTag);
  const auto cardTag = g_pAnarchyFloatingGlobalState->config.cardTag->value();
  const auto tabTag = g_pAnarchyFloatingGlobalState->config.tabTag->value();
  const auto tiledWith = [&](const std::string &tag) { return !tag.empty() && !PWINDOW->isFloating() && PWINDOW->m_ruleApplicator->m_tagKeeper.isTagged(tag); };
  m_behind = tiledWith(cardTag);
  m_tab = tiledWith(tabTag);
  m_card = m_behind || m_tab;
  if (m_card)
    m_hidden = m_bFollowsDecorationMode = false;
  const auto isTagged = [&](const std::string &tag) { return m_card && !tag.empty() && PWINDOW->m_ruleApplicator->m_tagKeeper.isTagged(tag); };
  m_more = isTagged(g_pAnarchyFloatingGlobalState->config.moreTag->value());
  if (const bool COVERED = isTagged(g_pAnarchyFloatingGlobalState->config.coveredTag->value()); COVERED != m_covered) {
    m_covered = COVERED;
    for (const auto &weak : g_pAnarchyFloatingGlobalState->bars)
      if (const auto BAR = weak.lock(); BAR && BAR->m_more)
        BAR->damageEntire();
  }
  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pAnarchyFloatingGlobalState->barColorRuleIdx))
    m_bForcedBarColor = CHyprColor(
        Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pAnarchyFloatingGlobalState->barColorRuleIdx)->effect).value_or(0));
  if (PWINDOW->m_ruleApplicator->m_otherProps.props.contains(g_pAnarchyFloatingGlobalState->titleColorRuleIdx))
    m_bForcedTitleColor =
        CHyprColor(Config::ParserUtils::parseColor(PWINDOW->m_ruleApplicator->m_otherProps.props.at(g_pAnarchyFloatingGlobalState->titleColorRuleIdx)->effect)
                       .value_or(0));

  // Focus changes in the middle of a pointer event, and the cards with it.
  if (g_pAnarchyFloatingGlobalState->cardsPassed)
    letPointerPass(m_behind);
  if (prevCard != m_card) {
    m_bWindowSizeChanged = true;
    m_iconTexByScale.clear();
  }
  if (prevHidden != m_hidden || prevCard != m_card) {
    if (m_hidden)
      clearTopEdgeCursor();
    g_pDecorationPositioner->repositionDeco(this);
    if (const auto monitor = PWINDOW->m_monitor.lock())
      monitor->m_scheduledRecalc = true;
  }
  if (prevForcedTitleColor != m_bForcedTitleColor)
    m_bTitleColorChanged = true;
}

void CAnarchyFloatingHyprBar::damageOnButtonHover() {
  if (m_hidden || !g_pAnarchyFloatingGlobalState->config.enabled->value() || !inputIsValid()) {
    if (m_iButtonHoverState != 0) {
      m_iButtonHoverState = 0;
      damageEntire();
    }
    return;
  }

  const auto BARPADDING = g_pAnarchyFloatingGlobalState->config.barPadding->value();
  const auto BARBUTTONPADDING = g_pAnarchyFloatingGlobalState->config.barButtonPadding->value();
  const auto HEIGHT = barHeight();
  const auto ALIGNBUTTONS = g_pAnarchyFloatingGlobalState->config.barButtonsAlignment->value();
  const bool BUTTONSRIGHT = ALIGNBUTTONS != "left";

  const auto BARBUF = Vector2D{(int)assignedBoxGlobal().w, HEIGHT};
  const auto visibleCount = getVisibleButtonCount(BARBUTTONPADDING, BARPADDING, BARBUF, 1.0f);
  float offset = BARPADDING;

  const auto COORDS = cursorRelativeToBar();

  unsigned int hoverState = 0;
  for (size_t i = 0; i < visibleCount; ++i) {
    const auto &b = buttons()[i];
    Vector2D currentPos = Vector2D{(BUTTONSRIGHT ? BARBUF.x - b.size - offset : offset), (BARBUF.y - b.size) / 2.0}.floor();

    if (i < 32 && VECINRECT(COORDS, currentPos.x, currentPos.y, currentPos.x + b.size, currentPos.y + b.size))
      hoverState |= 1u << i;

    offset += BARBUTTONPADDING + b.size;
  }

  if (hoverState != m_iButtonHoverState) {
    m_iButtonHoverState = hoverState;
    damageEntire();
  }
}
