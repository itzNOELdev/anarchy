#define WLR_USE_UNSTABLE

#include <unistd.h>

#include <any>
#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/protocols/LayerShell.hpp>
#include <hyprland/src/desktop/view/WLSurface.hpp>
#include <hyprland/src/config/ConfigManager.hpp>
#include <hyprland/src/config/shared/parserUtils/ParserUtils.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleEffectContainer.hpp>
#include <hyprland/src/config/lua/bindings/LuaBindingsInternal.hpp>
#include <hyprland/src/config/lua/types/LuaConfigColor.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/layout/LayoutManager.hpp>
#include <hyprland/src/layout/target/Target.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>

#include <hyprutils/string/VarList.hpp>

#include <algorithm>
#include <format>

#include "appName.hpp"
#include "barDeco.hpp"
#include "globals.hpp"
#include <hyprland/src/pointer/cursor/CursorShapeOverrideController.hpp>

extern "C" {
#include <lua.h>
#include <lauxlib.h>
}

// Do NOT change this function.
APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }

static void exitAnarchyFloating();

static void onNewWindow(PHLWINDOW window) {
  if (!g_pAnarchyFloatingGlobalState)
    return;

  if (std::ranges::any_of(window->presentation().decorations(), [](const auto &d) { return d->getDisplayName() == "Hyprbar"; }))
    return;

  auto bar = makeShared<CAnarchyFloatingHyprBar>(window);
  g_pAnarchyFloatingGlobalState->bars.emplace_back(bar);
  bar->m_self = bar;
  HyprlandAPI::addWindowDecoration(ANARCHY_FLOATING_PHANDLE, window, std::move(bar));
}

static void onPreConfigReload() {
  if (!g_pAnarchyFloatingGlobalState)
    return;

  g_pAnarchyFloatingGlobalState->prevButtons = std::move(g_pAnarchyFloatingGlobalState->buttons);
  g_pAnarchyFloatingGlobalState->buttons.clear();
  g_pAnarchyFloatingGlobalState->buttonsTouched = false;
  anarchyAppCacheInvalidate();
}

static void onConfigReloaded() {
  if (!g_pAnarchyFloatingGlobalState)
    return;

  if (Config::mgr() && !Config::mgr()->configVerifPassed() && !g_pAnarchyFloatingGlobalState->buttonsTouched && g_pAnarchyFloatingGlobalState->buttons.empty())
    g_pAnarchyFloatingGlobalState->buttons = std::move(g_pAnarchyFloatingGlobalState->prevButtons);
  g_pAnarchyFloatingGlobalState->prevButtons.clear();
  g_pAnarchyFloatingGlobalState->buttonsTouched = false;

  for (auto &b : g_pAnarchyFloatingGlobalState->bars) {
    if (const auto bar = b.lock())
      bar->onConfigReloaded();
  }
}

static void onUpdateWindowRules(PHLWINDOW window) {
  if (!g_pAnarchyFloatingGlobalState)
    return;

  for (auto &b : g_pAnarchyFloatingGlobalState->bars) {
    const auto bar = b.lock();
    if (!bar || bar->getOwner() != window)
      continue;

    bar->updateRules();
    window->updateWindowData();
    return;
  }
}

int newAnarchyFloatingLuaButton(lua_State *L) {
  if (!g_pAnarchyFloatingGlobalState)
    return Config::Lua::Bindings::Internal::configError(L, "add_button: plugin is not initialized");

  g_pAnarchyFloatingGlobalState->buttonsTouched = true;

  if (!lua_istable(L, 1))
    return Config::Lua::Bindings::Internal::configError(L, "add_button: expected a table { bg_color, fg_color, size, icon, shape, action }");

  SAnarchyFloatingHyprButton button;

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "bg_color");

    Config::Lua::CLuaConfigColor parser(0);
    auto err = parser.parse(L);
    if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse bg_color");

    button.bgcol = parser.parsed();
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "fg_color");

    Config::Lua::CLuaConfigColor parser(0);
    auto err = parser.parse(L);
    if (err.errorCode != Config::Lua::PARSE_ERROR_OK)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: failed to parse fg_color");

    button.userfg = true;
    button.fgcol = parser.parsed();
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "size");

    int isNum = 0;
    const lua_Integer size = lua_tointegerx(L, -1, &isNum);
    if (lua_type(L, -1) != LUA_TNUMBER || !isNum || size < 1 || size > 512)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: size must be an integer between 1 and 512");

    button.size = static_cast<float>(size);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "icon");

    if (lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: icon must be a string");

    button.icon = lua_tostring(L, -1);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "shape");

    if (!lua_isnil(L, -1) && lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: shape must be a string");

    if (lua_type(L, -1) == LUA_TSTRING)
      button.shape = lua_tostring(L, -1);
  }

  {
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });

    lua_getfield(L, 1, "action");

    if (lua_type(L, -1) != LUA_TSTRING)
      return Config::Lua::Bindings::Internal::configError(L, "add_button: action must be a string");

    button.cmd = lua_tostring(L, -1);
  }

  g_pAnarchyFloatingGlobalState->buttons.push_back(std::move(button));

  return 0;
}

// Called once the icon set, its colors or the apps matched to it have changed.
int refreshAnarchyFloatingIcons(lua_State *L) {
  if (!g_pAnarchyFloatingGlobalState)
    return 0;

  anarchyAppCacheInvalidate();
  for (auto &b : g_pAnarchyFloatingGlobalState->bars) {
    if (const auto bar = b.lock())
      bar->onIconsChanged();
  }
  return 0;
}

// set_tabs(place, { address, ... }): the windows that share a place, in order.
int setAnarchyFloatingTabs(lua_State *L) {
  if (!g_pAnarchyFloatingGlobalState)
    return 0;
  if (lua_type(L, 1) != LUA_TSTRING || !lua_istable(L, 2))
    return Config::Lua::Bindings::Internal::configError(L, "set_tabs: expected a name and a table of window addresses");

  std::vector<uintptr_t> windows;
  for (lua_Integer i = 1;; i++) {
    lua_rawgeti(L, 2, i);
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });
    if (lua_type(L, -1) != LUA_TSTRING)
      break;
    windows.push_back(std::strtoull(lua_tostring(L, -1), nullptr, 16));
  }
  const std::string PLACE = lua_tostring(L, 1);
  if (windows.empty())
    g_pAnarchyFloatingGlobalState->tabs.erase(PLACE);
  else
    g_pAnarchyFloatingGlobalState->tabs[PLACE] = std::move(windows);

  for (const auto &weak : g_pAnarchyFloatingGlobalState->bars)
    if (const auto BAR = weak.lock())
      BAR->damageEntire();
  return 0;
}

static PHLWINDOW draggedWindow() {
  const auto &DRAG = g_layoutManager->dragController();
  const auto TARGET = DRAG->mode() == MBIND_MOVE ? DRAG->target() : nullptr;
  return TARGET ? TARGET->window() : nullptr;
}

// dragged(): the address of the window being dragged, if one is.
int draggedAnarchyFloatingWindow(lua_State *L) {
  const auto WINDOW = draggedWindow();
  if (!WINDOW)
    return 0;
  lua_pushstring(L, std::format("0x{:x}", (uintptr_t)WINDOW.get()).c_str());
  return 1;
}

// resize_dragged(width, height): another size for the window being dragged, which
// stays under the pointer where it was taken hold of. Hyprland places a dragged
// window from where the drag began, so the drag begins again.
int resizeDraggedAnarchyFloatingWindow(lua_State *L) {
  const auto WINDOW = draggedWindow();
  if (!WINDOW || !WINDOW->isFloating() || lua_type(L, 1) != LUA_TNUMBER || lua_type(L, 2) != LUA_TNUMBER)
    return 0;
  const auto TARGET = WINDOW->layoutTarget();
  const auto CURSOR = g_pInputManager->getMouseCoordsInternal();
  auto       box    = TARGET->position();
  const auto ACROSS = std::clamp((CURSOR.x - box.x) / std::max(1.0, box.w), 0.0, 1.0);
  const auto DOWN   = CURSOR.y - box.y;
  box.w             = std::max(1.0, (double)lua_tonumber(L, 1));
  // Held by the titlebar, which lies above the box, it keeps its distance.
  const auto BELOW = DOWN < 0 ? DOWN : std::clamp(DOWN / std::max(1.0, box.h), 0.0, 1.0) * lua_tonumber(L, 2);
  box.h            = std::max(1.0, (double)lua_tonumber(L, 2));
  box.x            = CURSOR.x - ACROSS * box.w;
  box.y            = CURSOR.y - BELOW;
  g_layoutManager->endDragTarget();
  g_layoutManager->setTargetGeom(box, TARGET);
  TARGET->warpPositionSize();
  g_layoutManager->beginDragTarget(TARGET, MBIND_MOVE);
  return 0;
}

// frame(address): how much the border and titlebar take around a window, on the
// left, top, right and bottom.
int frameOfAnarchyFloatingWindow(lua_State *L) {
  if (!g_pAnarchyFloatingGlobalState || lua_type(L, 1) != LUA_TSTRING)
    return 0;
  const auto ADDRESS = std::strtoull(lua_tostring(L, 1), nullptr, 16);
  for (const auto &weak : g_pAnarchyFloatingGlobalState->bars) {
    const auto BAR    = weak.lock();
    const auto WINDOW = BAR ? BAR->getOwner() : nullptr;
    if (!WINDOW || (uintptr_t)WINDOW.get() != ADDRESS)
      continue;
    const auto FRAME = WINDOW->getFullWindowReservedArea();
    lua_pushnumber(L, FRAME.topLeft.x);
    lua_pushnumber(L, FRAME.topLeft.y);
    lua_pushnumber(L, FRAME.bottomRight.x);
    lua_pushnumber(L, FRAME.bottomRight.y);
    return 4;
  }
  return 0;
}

// least(address): the smallest an app lets its window be.
int leastOfAnarchyFloatingWindow(lua_State *L) {
  if (lua_type(L, 1) != LUA_TSTRING)
    return 0;
  const auto ADDRESS = std::strtoull(lua_tostring(L, 1), nullptr, 16);
  for (const auto &weak : g_pAnarchyFloatingGlobalState->bars) {
    const auto BAR    = weak.lock();
    const auto WINDOW = BAR ? BAR->getOwner() : nullptr;
    if (!WINDOW || (uintptr_t)WINDOW.get() != ADDRESS)
      continue;
    const auto LEAST = WINDOW->minSize();
    if (!LEAST)
      return 0;
    lua_pushnumber(L, LEAST->x);
    lua_pushnumber(L, LEAST->y);
    return 2;
  }
  return 0;
}

// watch({ addresses }, ms): from now on, say at most that often which of these
// windows have drawn something new, as the event
// "anarchy-redraws,address:address". An empty list ends it.
int watchAnarchyWindows(lua_State *L) {
  if (!g_pAnarchyFloatingGlobalState || !lua_istable(L, 1))
    return 0;
  std::vector<uintptr_t> windows;
  for (lua_Integer i = 1;; i++) {
    lua_rawgeti(L, 1, i);
    Hyprutils::Utils::CScopeGuard x([L] { lua_pop(L, 1); });
    if (lua_type(L, -1) != LUA_TSTRING)
      break;
    windows.push_back(std::strtoull(lua_tostring(L, -1), nullptr, 16));
  }
  g_pAnarchyFloatingGlobalState->redraws.watch(windows, std::chrono::milliseconds(std::clamp((int)luaL_optnumber(L, 2, 33), 4, 1000)));
  return 0;
}

// wake(): layers out of sight under a fullscreen window get no frames, so what
// they ask for, such as to be above it, waits until they are seen again. This
// gives each a frame.
int wakeAnarchyLayers(lua_State *) {
  for (const auto &monitor : State::monitorState()->monitors())
    for (const auto &weak : monitor->m_layerSurfaceLayers[ZWLR_LAYER_SHELL_V1_LAYER_TOP])
      if (const auto LAYER = weak.lock(); LAYER && LAYER->mapped() && LAYER->isHiddenByFullscreen(monitor) && LAYER->wlSurface() && LAYER->wlSurface()->resource())
        LAYER->wlSurface()->resource()->frame(Time::steadyNow());
  return 0;
}

static void bringCardsBack() {
  for (const auto &weak : g_pAnarchyFloatingGlobalState->bars)
    if (const auto BAR = weak.lock())
      BAR->letPointerPass(false);
  g_pAnarchyFloatingGlobalState->cardsPassed = false;
}

// Of tiled windows that overlap, Hyprland gives the pointer to the one at the
// back. Cards are therefore out of its reach while it handles a pointer event,
// and only then, as nothing could focus them otherwise.
static void passCards() {
  auto &state = *g_pAnarchyFloatingGlobalState;
  if (state.cardsPassed)
    return;
  auto &any = state.cardsPassed;
  for (const auto &weak : state.bars) {
    if (const auto BAR = weak.lock(); BAR && BAR->isBehind()) {
      BAR->letPointerPass(true);
      any = true;
    }
  }
  if (any)
    state.cardsBack = g_pEventLoopManager->doLaterLock([] { bringCardsBack(); });
}

static PLUGIN_DESCRIPTION_INFO initializeAnarchyFloating(HANDLE handle) {
  if (g_pAnarchyFloatingGlobalState) {
    exitAnarchyFloating();
    throw std::runtime_error("[hb] Plugin already loaded");
  }

  ANARCHY_FLOATING_PHANDLE = handle;

  const std::string HASH = __hyprland_api_get_hash();
  const std::string CLIENT_HASH = __hyprland_api_get_client_hash();

  if (HASH != CLIENT_HASH) {
    HyprlandAPI::addNotification(ANARCHY_FLOATING_PHANDLE,
                                 "[hyprbars] Failure in initialization: Version mismatch (headers ver is not equal to running hyprland ver)",
                                 CHyprColor{1.0, 0.2, 0.2, 1.0}, 5000);
    throw std::runtime_error("[hb] Version mismatch");
  }

  auto state = makeUnique<SAnarchyFloatingGlobalState>();

  state->config.barColor = makeShared<Config::Values::CColorValue>("plugin:hyprbars:bar_color", "Change the bar color", 0x88333333);
  state->config.textColor = makeShared<Config::Values::CColorValue>("plugin:hyprbars:col.text", "Change the text color", 0xffffffff);
  state->config.inactiveBarColor =
      makeShared<Config::Values::CColorValue>("plugin:hyprbars:bar_color_inactive", "Inactive title bar color; transparent means use bar_color", 0x00000000);
  state->config.inactiveButtonColor = makeShared<Config::Values::CColorValue>(
      "plugin:hyprbars:inactive_button_color", "Change the inactive button's color. 0x00000000 means unset", 0x00000000);
  state->config.barHeight = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_height", "Change the bar's height", 15);
  state->config.barTextSize = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_text_size", "Change the bar's text size", 10);
  state->config.barTextWeight =
      makeShared<Config::Values::CFontWeightValue>("plugin:hyprbars:bar_text_weight", "Bar's title text weight (e.g. \"bold\" or an integer 100-1000)", 400);
  state->config.barTitleEnabled =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_title_enabled", "Whether to enable titles in the bar", true);
  state->config.barAppIcon =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_app_icon", "Whether to show the app's icon in the bar", false);
  state->config.barBlur =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_blur", "Whether to enable blur of the bar", false);
  state->config.barTextFont = makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_text_font", "Bar's text font", "Sans");
  state->config.barTextAlign =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_text_align", "Bar's text alignment", "center");
  state->config.barPartOfWindow =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_part_of_window", "Whether the bar is a part of the window (reserves space)", true);
  state->config.barPrecedenceOverBorder =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:bar_precedence_over_border", "Whether the bar is before, or after the border", false);
  state->config.barButtonsAlignment =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:bar_buttons_alignment", "Alignment of the bar buttons", "right");
  state->config.barPadding = makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_padding", "Padding of the bar", 7);
  state->config.barButtonPadding =
      makeShared<Config::Values::CIntValue>("plugin:hyprbars:bar_button_padding", "Padding of the bar buttons", 5);
  state->config.buttonRounding =
      makeShared<Config::Values::CIntValue>("plugin:hyprbars:button_rounding", "Button corner radius. -1 preserves the upstream circular style", -1);
  state->config.buttonBorderSize =
      makeShared<Config::Values::CIntValue>("plugin:hyprbars:button_border_size", "Width of the button border", 0);
  state->config.buttonBorderColor =
      makeShared<Config::Values::CColorValue>("plugin:hyprbars:button_border_color", "Color of the button border", 0x00000000);
  state->config.enabled = makeShared<Config::Values::CBoolValue>("plugin:hyprbars:enabled", "Whether bars are enabled", false);
  state->config.iconOnHover =
      makeShared<Config::Values::CBoolValue>("plugin:hyprbars:icon_on_hover", "Whether to use an icon on hover of the buttons", false);
  state->config.onDoubleClick =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:on_double_click", "Action to execute on double click of the bar", "");
  state->config.workspaceTag =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:workspace_tag", "Restrict bars to windows with this tag", "");
  state->config.endlessTag =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:endless_tag", "Leave windows with this tag where they are dropped, off the screen as well", "");
  state->config.cardTag =
      makeShared<Config::Values::CStringValue>("plugin:hyprbars:card_tag", "Show the app's icon and name over tiled windows with this tag", "");
  state->config.moreTag = makeShared<Config::Values::CStringValue>("plugin:hyprbars:more_tag", "The card that counts the covered ones on its bar", "");
  state->config.coveredTag = makeShared<Config::Values::CStringValue>("plugin:hyprbars:covered_tag", "The cards that are out of sight", "");
  state->config.tabTag = makeShared<Config::Values::CStringValue>("plugin:hyprbars:tab_tag", "The tiled windows whose bar shows a tab for each that shares their place", "");
  state->config.onMoreClick = makeShared<Config::Values::CStringValue>("plugin:hyprbars:on_more_click", "Command to run on a click on that count", "");
  state->config.cardHeight = makeShared<Config::Values::CIntValue>("plugin:hyprbars:card_height", "The height of the bar on those", 24);

  const SP<Config::Values::IValue> configValues[] = {
      state->config.barColor,
      state->config.textColor,
      state->config.inactiveBarColor,
      state->config.inactiveButtonColor,
      state->config.barHeight,
      state->config.barTextSize,
      state->config.barTextWeight,
      state->config.barTitleEnabled,
      state->config.barAppIcon,
      state->config.barBlur,
      state->config.barTextFont,
      state->config.barTextAlign,
      state->config.barPartOfWindow,
      state->config.barPrecedenceOverBorder,
      state->config.barButtonsAlignment,
      state->config.barPadding,
      state->config.barButtonPadding,
      state->config.buttonRounding,
      state->config.buttonBorderSize,
      state->config.buttonBorderColor,
      state->config.enabled,
      state->config.workspaceTag,
      state->config.endlessTag,
      state->config.cardTag,
      state->config.cardHeight,
      state->config.moreTag,
      state->config.coveredTag,
      state->config.tabTag,
      state->config.onMoreClick,
      state->config.iconOnHover,
      state->config.onDoubleClick,
  };

  for (const auto &value : configValues) {
    if (!HyprlandAPI::addConfigValueV2(ANARCHY_FLOATING_PHANDLE, value))
      throw std::runtime_error(std::string("[hb] Failed to register config value ") + value->name());
  }

  if (!HyprlandAPI::addLuaFunction(ANARCHY_FLOATING_PHANDLE, "hyprbars", "add_button", ::newAnarchyFloatingLuaButton))
    throw std::runtime_error("[hb] Failed to register hyprbars.add_button");
  if (!HyprlandAPI::addLuaFunction(ANARCHY_FLOATING_PHANDLE, "hyprbars", "refresh_icons", ::refreshAnarchyFloatingIcons))
    throw std::runtime_error("[hb] Failed to register hyprbars.refresh_icons");

  if (!HyprlandAPI::addLuaFunction(ANARCHY_FLOATING_PHANDLE, "hyprbars", "set_tabs", ::setAnarchyFloatingTabs))
    throw std::runtime_error("[hb] Failed to register hyprbars.set_tabs");
  for (const auto &[name, function] : {std::pair{"dragged", ::draggedAnarchyFloatingWindow}, std::pair{"resize_dragged", ::resizeDraggedAnarchyFloatingWindow}, std::pair{"frame", ::frameOfAnarchyFloatingWindow}, std::pair{"least", ::leastOfAnarchyFloatingWindow}, std::pair{"watch", ::watchAnarchyWindows}, std::pair{"wake", ::wakeAnarchyLayers}})
    if (!HyprlandAPI::addLuaFunction(ANARCHY_FLOATING_PHANDLE, "hyprbars", name, function))
      throw std::runtime_error(std::string("[hb] Failed to register hyprbars.") + name);

  g_pAnarchyFloatingGlobalState = std::move(state);
  g_pAnarchyFloatingGlobalState->nobarRuleIdx = Desktop::Rule::windowEffects()->registerEffect("hyprbars:no_bar");
  g_pAnarchyFloatingGlobalState->barColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("hyprbars:bar_color");
  g_pAnarchyFloatingGlobalState->titleColorRuleIdx = Desktop::Rule::windowEffects()->registerEffect("hyprbars:title_color");

  g_pAnarchyFloatingGlobalState->listeners.windowOpen = Event::bus()->m_events.window.open.listen([](PHLWINDOW w) { onNewWindow(w); });
  g_pAnarchyFloatingGlobalState->listeners.windowUpdateRules = Event::bus()->m_events.window.updateRules.listen([](PHLWINDOW w) { onUpdateWindowRules(w); });
  g_pAnarchyFloatingGlobalState->listeners.preConfigReload = Event::bus()->m_events.config.preReload.listen([] { onPreConfigReload(); });
  g_pAnarchyFloatingGlobalState->listeners.configReloaded = Event::bus()->m_events.config.reloaded.listen([] { onConfigReloaded(); });

  // Before any bar listens, so these run first.
  auto &listeners         = g_pAnarchyFloatingGlobalState->listeners;
  auto &mouse             = Event::bus()->m_events.input.mouse;
  auto &touch             = Event::bus()->m_events.input.touch;
  listeners.mouseMove     = mouse.move.listen([](Vector2D, Event::SCallbackInfo &) { passCards(); });
  listeners.mouseButton   = mouse.button.listen([](IPointer::SButtonEvent, Event::SCallbackInfo &) { passCards(); });
  listeners.mouseAxis     = mouse.axis.listen([](IPointer::SAxisEvent, Event::SCallbackInfo &) { passCards(); });
  listeners.touchDown     = touch.down.listen([](ITouch::SDownEvent, Event::SCallbackInfo &) { passCards(); });
  listeners.touchMotion   = touch.motion.listen([](ITouch::SMotionEvent, Event::SCallbackInfo &) { passCards(); });

  // add deco to existing windows
  for (auto &w : Desktop::windowState()->windows()) {
    if (!validMapped(w))
      continue;

    onNewWindow(w);
  }

  return {"hyprbars", "A plugin to add title bars to windows.", "Vaxry", "1.0"};
}

static void exitAnarchyFloating() {
  if (!g_pAnarchyFloatingGlobalState)
    return;

  g_pAnarchyFloatingGlobalState->listeners = {};
  bringCardsBack();

  if (g_pAnarchyFloatingGlobalState->topEdgeCursorOwner) {
    g_pAnarchyFloatingGlobalState->topEdgeCursorOwner = nullptr;
    Pointer::Cursor::overrideController->unsetOverride(Pointer::Cursor::CURSOR_OVERRIDE_UNKNOWN);
  }

  const auto existingBars = g_pAnarchyFloatingGlobalState->bars;
  for (auto &b : existingBars) {
    if (const auto bar = b.lock())
      HyprlandAPI::removeWindowDecoration(ANARCHY_FLOATING_PHANDLE, bar.get());
  }

  for (auto &m : State::monitorState()->monitors())
    m->m_scheduledRecalc = true;

  if (g_pHyprRenderer)
    g_pHyprRenderer->context().m_pass.removeAllOfType("CAnarchyFloatingBarPassElement");

  Desktop::Rule::windowEffects()->unregisterEffect(g_pAnarchyFloatingGlobalState->barColorRuleIdx);
  Desktop::Rule::windowEffects()->unregisterEffect(g_pAnarchyFloatingGlobalState->titleColorRuleIdx);
  Desktop::Rule::windowEffects()->unregisterEffect(g_pAnarchyFloatingGlobalState->nobarRuleIdx);
  g_pAnarchyFloatingGlobalState.reset();
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) { return initializeAnarchyFloating(handle); }
APICALL EXPORT void PLUGIN_EXIT() { exitAnarchyFloating(); }
