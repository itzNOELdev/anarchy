// Draws the windows of a workspace smaller than they are, so more of an endless
// layout fits on the screen. Only the drawing changes: the windows keep their
// size and place, and anarchy/default/hypr/atlas.lua decides what to show.

#include <any>
#include <chrono>
#include <cmath>
#include <format>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>
// What the pass has to draw, and where, can't be asked for.
#define private public
#include <hyprland/src/render/pass/Pass.hpp>
#undef private

#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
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
  } camera;

  CFunctionHook *shouldRender = nullptr, *simplify = nullptr;
  CHyprSignalListener onStage, onMove, onAxis;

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

  // A window beyond the edge of the monitor is in view all the same.
  bool shouldRenderHere(Render::IHyprRenderer *renderer, PHLWINDOW window, PHLMONITOR monitor) {
    if (zoomed(monitor) && window && window->mapped() && !window->isHidden() && window->m_workspace && window->m_workspace == monitor->m_activeWorkspace)
      return true;
    return reinterpret_cast<bool (*)(Render::IHyprRenderer *, PHLWINDOW, PHLMONITOR)>(shouldRender->m_original)(renderer, window, monitor);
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

    // The region is shrunk along with the windows, to the whole monitor again.
    const auto now = view();
    const CRegion whole{CBox{now.at * monitor->m_scale * (-1 / now.zoom), monitor->m_transformedSize / now.zoom}.expand(2)};
    bool inside = false;
    for (auto &data : pass->m_passElements) {
      if (isHint(data))
        inside = begins(data);
      // A border keeps its width on the screen, or it would shrink to nothing.
      else if (inside && data.element->type() == EK_BORDER) {
        auto &size = static_cast<CBorderPassElement *>(data.element.get())->m_data.borderSize;
        if (size > 0)
          size = std::ceil(size / now.zoom);
      }
      data.elementDamage = inside ? whole : pass->m_damage;
      data.discard = false;
    }
  }

  void stage(const Event::SRenderStageEvent &event) {
    if (!zoomed(event.monitor))
      return;

    if (event.stage == RENDER_POST) {
      if (camera.leaving && progress() >= 1)
        camera.monitor.reset();
      // Windows report what changed where they are, not where they are drawn, so
      // everything is drawn afresh for as long as this is up.
      g_pHyprRenderer->damageMonitor(event.monitor);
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

  // show(monitor, zoom, x, y, milliseconds)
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
      glide(to, length, false);
    }
    return 0;
  }

  // hide(milliseconds)
  int hide(lua_State *lua) {
    glide({}, luaL_checknumber(lua, 1), true);
    return 0;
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

  shouldRender = hook(handle, "shouldRenderWindow", "IHyprRenderer::shouldRenderWindow(Hyprutils::Memory::CSharedPointer<Desktop::View::CWindow>, Hyprutils::Memory::CSharedPointer<Monitor::CMonitor>)",
                      reinterpret_cast<void *>(shouldRenderHere));
  simplify = hook(handle, "simplify", "CRenderPass::simplify(", reinterpret_cast<void *>(simplifyHere));

  auto &events = Event::bus()->m_events;
  onStage = events.render.stage.listen([](const Event::SRenderStageEvent &event) { stage(event); });
  // The pointer is over the picture of a window, not the window.
  const auto swallow = [](const auto &, Event::SCallbackInfo &info) {
    if (camera.monitor.lock() && !camera.leaving)
      info.cancelled = true;
  };
  onMove = events.input.mouse.move.listen(swallow);
  onAxis = events.input.mouse.axis.listen(swallow);

  if (!HyprlandAPI::addLuaFunction(handle, "roam", "show", show) || !HyprlandAPI::addLuaFunction(handle, "roam", "hide", hide))
    throw std::runtime_error("[roam] Failed to register its functions");
  return {"roam", "Zooms a workspace out", "Anarchy", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
  onStage.reset();
  onMove.reset();
  onAxis.reset();
}
