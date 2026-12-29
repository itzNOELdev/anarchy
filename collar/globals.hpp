#pragma once

#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <map>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/config/values/types/StringValue.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/FontWeightValue.hpp>

#include "redraws.hpp"

inline HANDLE ANARCHY_FLOATING_PHANDLE = nullptr;

struct SAnarchyFloatingHyprButton {
  std::string cmd = "";
  bool userfg = false;
  CHyprColor fgcol = CHyprColor(0, 0, 0, 0);
  CHyprColor bgcol = CHyprColor(0, 0, 0, 0);
  float size = 10;
  std::string icon = "";
  // Names an icon the plugin draws itself, in place of the icon text.
  std::string shape = "";
  // Icon textures keyed by monitor scale x100: a window can be drawn on
  // monitors of different scales in the same frame.
  std::map<int, SP<Render::ITexture>> iconTex;
};

class CAnarchyFloatingHyprBar;

struct SAnarchyFloatingGlobalState {
  std::vector<SAnarchyFloatingHyprButton> buttons;
  std::vector<SAnarchyFloatingHyprButton> prevButtons;
  bool buttonsTouched = false;
  std::vector<WP<CAnarchyFloatingHyprBar>> bars;
  // The windows that share a place, in the order of their tabs, by the name the
  // layout gave the place.
  std::map<std::string, std::vector<uintptr_t>> tabs;
  uint32_t nobarRuleIdx = 0;
  uint32_t barColorRuleIdx = 0;
  uint32_t titleColorRuleIdx = 0;
  // The bar whose top-edge resize cursor is showing. The cursor override is
  // global, so only the bar that set it clears it.
  CAnarchyFloatingHyprBar *topEdgeCursorOwner = nullptr;

  struct {
    SP<Config::Values::CColorValue> barColor, textColor, inactiveBarColor, inactiveButtonColor, buttonBorderColor;
    SP<Config::Values::CIntValue> barHeight;
    SP<Config::Values::CIntValue> barTextSize;
    SP<Config::Values::CFontWeightValue> barTextWeight;
    SP<Config::Values::CIntValue> barPadding;
    SP<Config::Values::CIntValue> barButtonPadding;
    SP<Config::Values::CIntValue> buttonRounding;
    SP<Config::Values::CIntValue> buttonBorderSize;
    SP<Config::Values::CBoolValue> barBlur, barTitleEnabled, barAppIcon, barPartOfWindow, barPrecedenceOverBorder, enabled, iconOnHover;
    SP<Config::Values::CStringValue> barTextFont, barTextAlign, barButtonsAlignment, onDoubleClick, workspaceTag, endlessTag, cardTag, moreTag, coveredTag, tabTag, onMoreClick;
    SP<Config::Values::CIntValue> cardHeight;
  } config;

  // Declared last so listeners disconnect before state tears down.
  struct {
    CHyprSignalListener windowOpen;
    CHyprSignalListener windowUpdateRules;
    CHyprSignalListener preConfigReload;
    CHyprSignalListener configReloaded;
    CHyprSignalListener mouseMove, mouseButton, mouseAxis, touchDown, touchMotion;
  } listeners;
  CAnarchyRedraws redraws;
  UP<SEventLoopDoLaterLock> cardsBack;
  bool cardsPassed = false;
};

inline UP<SAnarchyFloatingGlobalState> g_pAnarchyFloatingGlobalState;
