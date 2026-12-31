// A camera over the windows of an Atlas or a Canvas, which zooms out and moves
// about. Only the drawing changes: the windows keep their size and place, and the
// pointer is told where on them it is. reynard/default/hypr/camera.lua moves the
// camera for the keyboard; the touchpad and mouse move it from here.

#include <any>
#include <chrono>
#include <cmath>
#include <format>

#include <hyprland/src/keybinds/Manager.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
// What the pass has to draw, and where, can't be asked for.
#define private public
#include <hyprland/src/render/pass/Pass.hpp>
#undef private

#include <hyprland/src/desktop/state/ViewHitTester.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/layout/algorithm/Algorithm.hpp>
#include <hyprland/src/layout/algorithm/TiledAlgorithm.hpp>
#include <hyprland/src/layout/space/Space.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/protocols/XDGShell.hpp>
#include <hyprland/src/render/Context.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/pass/BorderPassElement.hpp>
#include <hyprland/src/render/pass/RendererHintsPassElement.hpp>
#include <hyprland/src/state/MonitorState.hpp>

extern "C" {
#include <lauxlib.h>
#include <lua.h>
}

namespace {
  using Clock = std::chrono::steady_clock;
  using Modif = Render::SRenderModifData;

  // Where the windows are drawn: their place on the monitor, in logical pixels,
  // times `zoom`, plus `at`.
  struct View {
    double zoom = 1;
    Vector2D at;
  };

  struct {
    PHLMONITORREF monitor;
    View from, to;
    Clock::time_point start;
    double length = 0;
    bool leaving = false;
    // Moved by hand, rather than showing what it was asked to.
    bool free = false;
  } camera;

  constexpr double FURTHEST = 0.05;
  // Let go this close to full size, it goes the rest of the way.
  constexpr double NEARLY_FULL = 0.92;
  constexpr double SCROLL_SPEED = 1.5;
  // How far four fingers go before it counts.
  constexpr double STEP = 60;
  // How long a flick carries on for, and the pause that ends it, in milliseconds.
  constexpr double COAST = 160, COASTING = 450;
  constexpr uint32_t PAUSE = 60;
  // The fastest a flick counts for, in pixels a millisecond.
  constexpr double FASTEST = 5;
  constexpr uint32_t SUPER = 64, CTRL = 4;

  HANDLE plugin = nullptr;
  CFunctionHook *shouldRender = nullptr, *windowAt = nullptr, *simplify = nullptr, *mouseCoords = nullptr, *positionPopup = nullptr;
  std::vector<CFunctionHook *> damage;
  bool damaging = false;
  std::vector<CHyprSignalListener> listeners;
  double pinchedFrom = 0;
  bool pinching = false;
  // The fingers of the swipe that is the camera's, and how far they have gone.
  uint32_t swiping = 0;
  Vector2D swiped;
  // How fast a hand is moving the camera, in pixels a millisecond.
  Vector2D speed;
  uint32_t lastMove = 0;
  bool scrolling = false;
  // The workspaces that are a canvas, or aren't if that is the default. Their
  // windows float, so no layout says so.
  std::vector<uint32_t> canvases;
  bool canvasByDefault = false;
  // The layouts that take every swipe for themselves.
  std::vector<std::string> ownGestures;

  double progress() {
    const double passed = std::chrono::duration<double, std::milli>(Clock::now() - camera.start).count();
    return passed >= camera.length ? 1 : passed / camera.length;
  }

  // Eased as Hyprland moves windows (easeOutQuint), so the two keep in step.
  View view() {
    const double eased = 1 - std::pow(1 - progress(), 5);
    return {std::lerp(camera.from.zoom, camera.to.zoom, eased), camera.from.at + (camera.to.at - camera.from.at) * eased};
  }

  bool zoomed(const PHLMONITOR &monitor) { return monitor && camera.monitor.lock() == monitor; }

  void glide(View to, double length, bool leaving) {
    camera.from = view();
    camera.to = to;
    camera.start = Clock::now();
    camera.length = length;
    camera.leaving = leaving;
    if (const auto monitor = camera.monitor.lock())
      g_pHyprRenderer->damageMonitor(monitor);
  }

  Vector2D sizeOf(const PHLMONITOR &monitor) { return monitor->m_size; }

  Vector2D pointer() { return Pointer::mgr()->position(); }

  Vector2D toWindows(const Vector2D &point, const PHLMONITOR &monitor) {
    const auto now = view();
    return (point - monitor->m_position - now.at) / now.zoom + monitor->m_position;
  }

  bool overPanel(const Vector2D &point, const PHLMONITOR &monitor) {
    Vector2D local;
    PHLLS found;
    const auto &tester = Desktop::viewState()->hitTest();
    if (tester.layerPopupSurfaceAt(point, monitor, &local, &found))
      return true;
    // Overlay, then top.
    for (const int layer : {3, 2})
      if (tester.layerSurfaceAt(point, &monitor->m_layerSurfaceLayers[layer], &local, &found))
        return true;
    return false;
  }

  // Everything that asks where the pointer is hears where it is among the
  // windows, unless it is on something drawn over them, such as the bar.
  Vector2D mouseCoordsHere(CInputManager *input) {
    const auto point = reinterpret_cast<Vector2D (*)(CInputManager *)>(mouseCoords->m_original)(input);
    const auto monitor = camera.monitor.lock();
    if (!monitor || !CBox{monitor->m_position, sizeOf(monitor)}.containsPoint(point) || overPanel(point, monitor))
      return point;
    return toWindows(point, monitor);
  }

  // A menu is kept on the screen its window is on. That is where the camera has the
  // window, not where it really is, which can be far off the side.
  void positionPopupHere(CXDGPopupResource *popup, const CBox &room, const Vector2D &at) {
    const auto position = reinterpret_cast<void (*)(CXDGPopupResource *, const CBox &, const Vector2D &)>(positionPopup->m_original);
    auto parent = popup->m_parent.lock();
    while (parent && parent->m_popup)
      parent = parent->m_popup->m_parent.lock();
    const auto window = parent && parent->m_toplevel ? parent->m_toplevel->m_window.lock() : nullptr;
    const auto monitor = camera.monitor.lock();
    if (!window || !monitor || camera.leaving || window->m_workspace != monitor->m_activeWorkspace)
      return position(popup, room, at);
    const auto shown = monitor->logicalBoxMinusReserved();
    position(popup, {toWindows(shown.pos(), monitor), shown.size() / view().zoom}, at);
  }

  bool overWindow(const PHLMONITOR &monitor) {
    return Desktop::viewState()->hitTest().windowAtWorkspace(toWindows(pointer(), monitor), monitor->m_activeWorkspace, 0) != nullptr;
  }

  bool isCanvas(const PHLWORKSPACE &workspace) {
    const auto id = workspace ? workspace->numberedID() : std::nullopt;
    return id && std::ranges::contains(canvases, *id) != canvasByDefault;
  }

  std::string layoutOf(const PHLWORKSPACE &workspace) {
    if (isCanvas(workspace))
      return "canvas";
    if (!workspace || !workspace->space() || !workspace->space()->algorithm())
      return "";
    const auto &tiled = workspace->space()->algorithm()->tiledAlgo();
    const auto name = tiled ? tiled->layoutName().value_or("") : "";
    return name.starts_with("lua:") ? name.substr(4) : name;
  }

  // The monitor under the pointer, if it shows a layout the camera can move over.
  PHLMONITOR atlasHere() {
    for (const auto &monitor : State::monitorState()->monitors()) {
      if (!CBox{monitor->m_position, sizeOf(monitor)}.containsPoint(pointer()))
        continue;
      const auto layout = layoutOf(monitor->m_activeWorkspace);
      const bool endless = (layout == "atlas" || layout == "canvas") && !monitor->m_activeSpecialWorkspace;
      return endless && !overPanel(pointer(), monitor) ? monitor : nullptr;
    }
    return nullptr;
  }

  bool hasOwnGestures(const PHLMONITOR &monitor) { return std::ranges::contains(ownGestures, layoutOf(monitor->m_activeWorkspace)); }

  void tellAtlas(const std::string &what) { HyprlandAPI::invokeHyprctlCommand("eval", what); }

  void moveTo(const PHLMONITOR &monitor, View to) {
    const bool begins = !camera.free || camera.leaving || !zoomed(monitor);
    camera.monitor = monitor;
    camera.from = camera.to = to;
    camera.length = 0;
    camera.leaving = false;
    camera.free = true;
    if (begins)
      tellAtlas("o.layouts.camera_taken()");
    g_pHyprRenderer->damageMonitor(monitor);
    g_pInputManager->simulateMouseMovement();
  }

  // Keeps what is under the pointer under it.
  void zoomTo(const PHLMONITOR &monitor, double zoom) {
    const auto now = zoomed(monitor) ? view() : View{};
    const auto fixed = pointer() - monitor->m_position;
    zoom = std::clamp(zoom, FURTHEST, 1.0);
    moveTo(monitor, {zoom, fixed - (fixed - now.at) * (zoom / now.zoom)});
  }

  void pan(const PHLMONITOR &monitor, const Vector2D &by) {
    const auto now = zoomed(monitor) ? view() : View{};
    moveTo(monitor, {now.zoom, now.at + by});
  }

  void moved(const Vector2D &by, uint32_t time) {
    const uint32_t passed = time - lastMove;
    speed = passed > PAUSE ? Vector2D{} : speed * 0.6 + by / std::max(passed, 1u) * 0.4;
    if (speed.size() > FASTEST)
      speed = speed * (FASTEST / speed.size());
    lastMove = time;
  }

  // The camera is let go: a flick carries it on, and near full size the layout
  // takes it the rest of the way.
  void letGo(uint32_t time) {
    const auto monitor = camera.monitor.lock();
    const auto coast = time - lastMove > PAUSE ? Vector2D{} : speed * COAST;
    speed = {};
    if (!monitor || !camera.free)
      return;
    const auto now = view();
    if (now.zoom < NEARLY_FULL) {
      if (coast.size() > 5)
        glide({now.zoom, now.at + coast}, COASTING, false);
      return;
    }
    auto middle = toWindows(monitor->m_position + sizeOf(monitor) / 2, monitor);
    if (isCanvas(monitor->m_activeWorkspace))
      middle = middle - coast / now.zoom;
    tellAtlas(std::format("o.layouts.camera_let_go({:.1f}, {:.1f})", middle.x, middle.y));
  }

  uint32_t modifiers() { return static_cast<uint32_t>(g_pInputManager->getModsFromAllKBs()); }

  void axis(const IPointer::SAxisEvent &event, Event::SCallbackInfo &info) {
    const auto monitor = atlasHere();
    if (!monitor)
      return;
    const auto held = modifiers();
    const bool touchpad = event.source == WL_POINTER_AXIS_SOURCE_FINGER, away = zoomed(monitor) && !camera.leaving;
    const bool vertical = event.axis == WL_POINTER_AXIS_VERTICAL_SCROLL;

    // Fingers lifted off the touchpad.
    if (touchpad && event.delta == 0) {
      if (scrolling && (isCanvas(monitor->m_activeWorkspace) || view().zoom < NEARLY_FULL))
        letGo(event.timeMs);
      info.cancelled = info.cancelled || scrolling;
      scrolling = false;
      return;
    }

    if (held == (SUPER | CTRL)) {
      if (vertical)
        zoomTo(monitor, (away ? view().zoom : 1) * std::exp(-event.delta / (touchpad ? 200 : 100)));
    } else if (touchpad && (held == SUPER || (away && held == 0 && !overWindow(monitor)))) {
      const auto by = Vector2D{vertical ? 0.0 : -event.delta, vertical ? -event.delta : 0.0} * SCROLL_SPEED;
      moved(by, event.timeMs);
      pan(monitor, by);
      scrolling = true;
    } else if (!touchpad && away && held == 0 && !overWindow(monitor)) {
      if (vertical)
        zoomTo(monitor, view().zoom * std::exp(-event.delta / 100));
    } else
      return;
    info.cancelled = true;
  }

  // Hyprland takes no notice of a click on the window the pointer was already
  // over, though the keyboard may have gone to another since.
  void button(const IPointer::SButtonEvent &event, Event::SCallbackInfo &) {
    const auto monitor = atlasHere();
    if (event.state != WL_POINTER_BUTTON_STATE_PRESSED || !zoomed(monitor) || !camera.free)
      return;
    if (const auto window = Desktop::viewState()->hitTest().windowAtWorkspace(toWindows(pointer(), monitor), monitor->m_activeWorkspace, 0))
      tellAtlas(std::format("o.layouts.camera_clicked('0x{:x}')", reinterpret_cast<uintptr_t>(window.get())));
  }

  // Two fingers over a window at full size are for the app, which may zoom too.
  void pinchBegin(const IPointer::SPinchBeginEvent &event, Event::SCallbackInfo &info) {
    const auto monitor = atlasHere();
    const bool away = zoomed(monitor) && !camera.leaving;
    pinching = monitor && (away || event.fingers > 2 || modifiers() == SUPER || !overWindow(monitor));
    if (!pinching)
      return;
    pinchedFrom = away ? view().zoom : 1;
    info.cancelled = true;
  }

  void pinchUpdate(const IPointer::SPinchUpdateEvent &event, Event::SCallbackInfo &info) {
    if (!pinching)
      return;
    info.cancelled = true;
    if (const auto monitor = atlasHere()) {
      zoomTo(monitor, pinchedFrom * event.scale);
      pan(monitor, event.delta);
    }
  }

  void pinchEnd(const IPointer::SPinchEndEvent &event, Event::SCallbackInfo &info) {
    if (!pinching)
      return;
    pinching = false;
    info.cancelled = true;
    letGo(event.timeMs);
  }

  // On a layout with gestures of its own no swipe is Hyprland's. Three fingers
  // carry the camera, and four step to the next window; both pull the windows
  // along, so moving left shows what is to the right. While something else has the
  // keys, as the overview of the workspaces does, it has the swipes too.
  void swipeBegin(const IPointer::SSwipeBeginEvent &event, Event::SCallbackInfo &info) {
    const auto monitor = atlasHere();
    swiping = event.fingers > 2 && monitor && ((zoomed(monitor) && !camera.leaving) || (hasOwnGestures(monitor) && Keybinds::mgr()->currentSubmap().empty())) ? event.fingers : 0;
    swiped = {};
    info.cancelled = info.cancelled || swiping;
  }

  void swipeUpdate(const IPointer::SSwipeUpdateEvent &event, Event::SCallbackInfo &info) {
    if (!swiping)
      return;
    info.cancelled = true;
    swiped += event.delta;
    if (const auto monitor = atlasHere(); monitor && swiping == 3) {
      moved(event.delta * SCROLL_SPEED, event.timeMs);
      pan(monitor, event.delta * SCROLL_SPEED);
    }
  }

  void swipeEnd(const IPointer::SSwipeEndEvent &event, Event::SCallbackInfo &info) {
    if (!swiping)
      return;
    info.cancelled = true;
    if (swiping == 3) {
      letGo(event.timeMs);
    } else if (swiping == 4 && !event.cancelled && std::max(std::abs(swiped.x), std::abs(swiped.y)) >= STEP) {
      const bool sideways = std::abs(swiped.x) > std::abs(swiped.y);
      tellAtlas(std::format("o.layouts.focus('{}')()", sideways ? (swiped.x < 0 ? "r" : "l") : (swiped.y < 0 ? "d" : "u")));
    }
    swiping = 0;
  }

  // Windows report what changed where they are, not where they are drawn, so any
  // change draws the whole monitor again.
  void damaged() {
    const auto monitor = camera.monitor.lock();
    if (!monitor || damaging)
      return;
    damaging = true;
    g_pHyprRenderer->damageMonitor(monitor);
    damaging = false;
  }

  void damageSurfaceHere(Render::IHyprRenderer *renderer, SP<CWLSurfaceResource> surface, double x, double y, double scale) {
    reinterpret_cast<void (*)(Render::IHyprRenderer *, SP<CWLSurfaceResource>, double, double, double)>(damage[0]->m_original)(renderer, surface, x, y, scale);
    damaged();
  }

  void damageWindowHere(Render::IHyprRenderer *renderer, PHLWINDOW window, bool full) {
    reinterpret_cast<void (*)(Render::IHyprRenderer *, PHLWINDOW, bool)>(damage[1]->m_original)(renderer, window, full);
    damaged();
  }

  void damageBoxHere(Render::IHyprRenderer *renderer, const CBox &box, bool skip) {
    reinterpret_cast<void (*)(Render::IHyprRenderer *, const CBox &, bool)>(damage[2]->m_original)(renderer, box, skip);
    if (!skip)
      damaged();
  }

  // A window beyond the edge of the monitor is in view all the same.
  bool shouldRenderHere(Render::IHyprRenderer *renderer, PHLWINDOW window, PHLMONITOR monitor) {
    // What lies beyond the edge of a canvas isn't on the monitor next to it.
    if (window && monitor && isCanvas(window->m_workspace) && window->m_workspace != monitor->m_activeWorkspace && !(window->m_state & Desktop::View::WINDOW_STATE_PINNED))
      return false;
    if (zoomed(monitor) && window && window->mapped() && !window->isHidden() && window->m_workspace && window->m_workspace == monitor->m_activeWorkspace)
      return true;
    return reinterpret_cast<bool (*)(Render::IHyprRenderer *, PHLWINDOW, PHLMONITOR)>(shouldRender->m_original)(renderer, window, monitor);
  }

  // Nor is it under the pointer there. Hyprland goes by where windows are, so those that
  // aren't shown are taken off their workspace while it looks.
  PHLWINDOW windowAtHere(const Desktop::CViewHitTester *tester, const Vector2D &pos, uint16_t properties, PHLWINDOW ignored, PHLWORKSPACE workspace) {
    const auto look = [&] {
      return reinterpret_cast<PHLWINDOW (*)(const Desktop::CViewHitTester *, const Vector2D &, uint16_t, PHLWINDOW, PHLWORKSPACE)>(windowAt->m_original)(
        tester, pos, properties, ignored, workspace);
    };
    auto found = look();
    if (workspace || !found || !isCanvas(found->m_workspace))
      return found;
    const auto monitor = State::monitorState()->query().vec(pos).run();
    std::vector<std::pair<PHLWINDOW, PHLWORKSPACE>> away;
    while (monitor && found && isCanvas(found->m_workspace) && found->m_workspace != monitor->m_activeWorkspace && !(found->m_state & Desktop::View::WINDOW_STATE_PINNED)) {
      away.emplace_back(found, found->m_workspace);
      found->m_workspace = nullptr;
      found = look();
    }
    for (const auto &[window, was] : away)
      window->m_workspace = was;
    return found;
  }

  bool isHint(const Render::CRenderPass::SPassElementData &data) { return data.element->type() == EK_HINTS; }

  bool begins(const Render::CRenderPass::SPassElementData &data) {
    const auto &modif = static_cast<CRendererHintsPassElement *>(data.element.get())->m_data.renderModif;
    return modif && !modif->modifs.empty();
  }

  // Hyprland leaves out what another window covers, and what is off the monitor,
  // going by where the windows are rather than where they are drawn.
  void simplifyHere(Render::CRenderPass *pass, Render::CRenderContext &context, bool blur, const CRegion &live) {
    const auto monitor = context.m_data.pMonitor.lock();
    if (!zoomed(monitor) || !std::ranges::any_of(pass->m_passElements, isHint)) {
      reinterpret_cast<void (*)(Render::CRenderPass *, Render::CRenderContext &, bool, const CRegion &)>(simplify->m_original)(pass, context, blur, live);
      return;
    }

    // Most things move this region along with the windows, and it has to cover the
    // monitor after that. Borders and shadows take it as it is, so before it too.
    const auto now = view();
    const Vector2D size = monitor->m_transformedSize, from = now.at * monitor->m_scale * (-1 / now.zoom), to = from + size / now.zoom;
    const Vector2D least{std::min(from.x, 0.0), std::min(from.y, 0.0)}, most{std::max(to.x, size.x), std::max(to.y, size.y)};
    const CRegion whole{CBox{least, most - least}.expand(2)};
    bool inside = false;
    for (auto &data : pass->m_passElements) {
      if (isHint(data))
        inside = begins(data);
      // A border keeps its width on the screen, or it would shrink to nothing,
      // and goes on whole pixels, or it would lose one on two of its sides.
      else if (inside && data.element->type() == EK_BORDER) {
        auto &border = static_cast<CBorderPassElement *>(data.element.get())->m_data;
        if (border.borderSize > 0)
          border.borderSize = std::ceil(border.borderSize / now.zoom);
        const auto moved = now.at * monitor->m_scale;
        CBox drawn = border.box.copy().scale(now.zoom).translate(moved).round();
        // Slightly over, as what falls just short of a pixel is cut off there.
        drawn = {drawn.x + 0.01, drawn.y + 0.01, drawn.width + 0.01, drawn.height + 0.01};
        border.box = drawn.translate(moved * -1).scale(1 / now.zoom);
      }
      data.elementDamage = inside ? whole : pass->m_damage;
      data.discard = false;
    }
  }

  void stage(const Event::SRenderStageEvent &event) {
    if (!zoomed(event.monitor))
      return;

    if (event.stage == RENDER_POST) {
      if (progress() < 1) {
        g_pHyprRenderer->damageMonitor(event.monitor);
      } else if (camera.leaving) {
        camera.monitor.reset();
        camera.free = false;
        g_pHyprRenderer->damageMonitor(event.monitor);
        g_pInputManager->simulateMouseMovement();
      }
      return;
    }

    if (!event.context || (event.stage != RENDER_PRE_WINDOWS && event.stage != RENDER_POST_WINDOWS))
      return;
    Modif modif;
    if (event.stage == RENDER_PRE_WINDOWS) {
      const auto now = view();
      modif.modifs.emplace_back(Modif::RMOD_TYPE_SCALE, static_cast<float>(now.zoom));
      modif.modifs.emplace_back(Modif::RMOD_TYPE_TRANSLATE, Vector2D{now.at * event.monitor->m_scale});
    }
    event.context->get().m_pass.add(makeUnique<CRendererHintsPassElement>(CRendererHintsPassElement::SData{modif}));
  }

  // show(monitor, zoom, x, y, milliseconds), and whether it stays free to move
  int show(lua_State *lua) {
    const std::string name = luaL_checkstring(lua, 1);
    const View to{std::clamp(luaL_checknumber(lua, 2), 0.02, 1.0), {luaL_checknumber(lua, 3), luaL_checknumber(lua, 4)}};
    const double length = luaL_checknumber(lua, 5);
    for (const auto &monitor : State::monitorState()->monitors()) {
      if (monitor->m_name != name)
        continue;
      if (!zoomed(monitor)) {
        camera.monitor = monitor;
        camera.from = camera.to = {};
        camera.length = 0;
      }
      camera.free = lua_toboolean(lua, 6);
      glide(to, length, false);
    }
    return 0;
  }

  // hide(milliseconds)
  int hide(lua_State *lua) {
    glide({}, luaL_checknumber(lua, 1), true);
    return 0;
  }

  // Where the camera is, or is on its way to if the layout sent it: the zoom, and
  // where the corner of the monitor is drawn.
  int viewNow(lua_State *lua) {
    const bool away = camera.monitor.lock() && !camera.leaving;
    const View now = !away ? View{} : camera.free ? camera.to : view();
    lua_pushnumber(lua, now.zoom);
    lua_pushnumber(lua, now.at.x);
    lua_pushnumber(lua, now.at.y);
    return 3;
  }

  // canvases(by default, workspace, ...)
  int setCanvases(lua_State *lua) {
    canvasByDefault = lua_toboolean(lua, 1);
    canvases.clear();
    for (int i = 2; i <= lua_gettop(lua); ++i)
      canvases.push_back(luaL_checkinteger(lua, i));
    return 0;
  }

  // own_gestures(layout, ...)
  int setOwnGestures(lua_State *lua) {
    std::vector<std::string> layouts;
    for (int i = 1; i <= lua_gettop(lua); ++i)
      layouts.emplace_back(luaL_checkstring(lua, i));
    ownGestures = std::move(layouts);
    return 0;
  }

  // Where the pointer is among the windows.
  int pointerAt(lua_State *lua) {
    const auto point = g_pInputManager->getMouseCoordsInternal();
    lua_pushnumber(lua, point.x);
    lua_pushnumber(lua, point.y);
    return 2;
  }

  CFunctionHook *hook(HANDLE handle, const std::string &name, const std::string &signature, void *with) {
    for (const auto &match : HyprlandAPI::findFunctionsByName(handle, name)) {
      if (!match.demangled.contains(signature))
        continue;
      const auto made = HyprlandAPI::createFunctionHook(handle, match.address, with);
      if (made && made->hook())
        return made;
    }
    throw std::runtime_error(std::format("[roam] Failed to hook {}", signature));
  }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
  const std::string running = __hyprland_api_get_hash(), built = __hyprland_api_get_client_hash();
  if (running != built)
    throw std::runtime_error(std::format("[roam] built for Hyprland {}, not {}", built, running));

  plugin = handle;
  shouldRender = hook(handle, "shouldRenderWindow", "IHyprRenderer::shouldRenderWindow(Hyprutils::Memory::CSharedPointer<Desktop::View::CWindow>, Hyprutils::Memory::CSharedPointer<Monitor::CMonitor>)",
                      reinterpret_cast<void *>(shouldRenderHere));
  windowAt = hook(handle, "windowAtInternal", "CViewHitTester::windowAtInternal(", reinterpret_cast<void *>(windowAtHere));
  simplify = hook(handle, "simplify", "CRenderPass::simplify(", reinterpret_cast<void *>(simplifyHere));

  mouseCoords = hook(handle, "getMouseCoordsInternal", "CInputManager::getMouseCoordsInternal(", reinterpret_cast<void *>(mouseCoordsHere));
  positionPopup = hook(handle, "applyPositioning", "CXDGPopupResource::applyPositioning(", reinterpret_cast<void *>(positionPopupHere));
  damage.push_back(hook(handle, "damageSurface", "IHyprRenderer::damageSurface(", reinterpret_cast<void *>(damageSurfaceHere)));
  damage.push_back(hook(handle, "damageWindow", "IHyprRenderer::damageWindow(", reinterpret_cast<void *>(damageWindowHere)));
  damage.push_back(hook(handle, "damageBox", "IHyprRenderer::damageBox(Hyprutils::Math::CBox", reinterpret_cast<void *>(damageBoxHere)));

  auto &events = Event::bus()->m_events;
  listeners.push_back(events.render.stage.listen([](const Event::SRenderStageEvent &event) { stage(event); }));
  listeners.push_back(events.input.mouse.axis.listen(axis));
  listeners.push_back(events.input.mouse.button.listen(button));
  listeners.push_back(events.gesture.pinch.begin.listen(pinchBegin));
  listeners.push_back(events.gesture.pinch.update.listen(pinchUpdate));
  listeners.push_back(events.gesture.pinch.end.listen(pinchEnd));
  listeners.push_back(events.gesture.swipe.begin.listen(swipeBegin));
  listeners.push_back(events.gesture.swipe.update.listen(swipeUpdate));
  listeners.push_back(events.gesture.swipe.end.listen(swipeEnd));

  if (!HyprlandAPI::addLuaFunction(handle, "roam", "show", show) || !HyprlandAPI::addLuaFunction(handle, "roam", "view", viewNow) || !HyprlandAPI::addLuaFunction(handle, "roam", "canvases", setCanvases) ||
      !HyprlandAPI::addLuaFunction(handle, "roam", "pointer", pointerAt) || !HyprlandAPI::addLuaFunction(handle, "roam", "own_gestures", setOwnGestures) || !HyprlandAPI::addLuaFunction(handle, "roam", "hide", hide))
    throw std::runtime_error("[roam] Failed to register its functions");
  return {"roam", "Zooms a workspace out", "Reynard", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
  listeners.clear();
}
