#pragma once

#define WLR_USE_UNSTABLE

#include <map>
#include <hyprland/src/render/decorations/IHyprWindowDecoration.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/gl/GLTexture.hpp>
#include <hyprland/src/devices/IPointer.hpp>
#include <hyprland/src/devices/ITouch.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRule.hpp>
#include <hyprland/src/helpers/AnimatedVariable.hpp>
#include <hyprland/src/helpers/time/Time.hpp>
#include <hyprland/src/helpers/signal/Signal.hpp>
#include "globals.hpp"

#define private public
#include <hyprland/src/managers/input/InputManager.hpp>
#undef private

namespace Event {
struct SCallbackInfo;
}

class CAnarchyFloatingHyprBar : public IHyprWindowDecoration {
public:
  CAnarchyFloatingHyprBar(PHLWINDOW);
  virtual ~CAnarchyFloatingHyprBar();

  virtual SDecorationPositioningInfo getPositioningInfo();

  virtual void onPositioningReply(const SDecorationPositioningReply &reply);

  virtual void draw(Render::CRenderContext &ctx, PHLMONITOR monitor, const float &a, const Render::SWindowRenderPresentation &presentation);

  virtual eDecorationType getDecorationType();

  virtual void updateWindow(PHLWINDOW);

  virtual void damageEntire();

  virtual eDecorationLayer getDecorationLayer();

  virtual uint64_t getDecorationFlags();


  virtual std::string getDisplayName();

  PHLWINDOW getOwner();

  void updateRules();
  void onConfigReloaded();
  // Whether the pointer passes the window by, if it is a card.
  void letPointerPass(const bool pass);
  bool isBehind() const { return m_behind; }
  void onIconsChanged();

  WP<CAnarchyFloatingHyprBar> m_self;

private:
  SBoxExtents m_seExtents;

  PHLWINDOWREF m_pWindow;

  CBox m_bAssignedBox;

  SP<Render::ITexture> m_pTextTex;
  // Title textures keyed by monitor scale x100; see renderPass().
  std::map<int, SP<Render::ITexture>> m_titleTexByScale;
  // The app's icon, drawn before the title: its file, and a texture per
  // monitor scale as for the title. A file that would not load keeps an empty
  // texture, so it is tried once.
  std::string m_szIcon;
  // The window class it was found for.
  std::string m_szIconClass;
  std::map<int, SP<Render::ITexture>> m_iconTexByScale;

  bool m_bWindowSizeChanged = false;
  bool m_hidden = false;
  // A tiled window lying behind another: its bar says which app it is, and a
  // press on it brings the window up.
  bool m_card = false;
  // It lies under another, so the pointer has to pass it by.
  bool m_behind = false;
  // It shares its place with others, and its bar shows a tab for each.
  bool m_tab = false;
  // Names on the tabs, by what they say and the room they had.
  std::map<std::string, SP<Render::ITexture>> m_tabTex;
  // The last card in sight, which counts the covered ones behind it.
  bool m_more = false;
  bool m_covered = false;
  bool m_passed = false;
  SP<Render::ITexture> m_moreTex;
  int m_moreCount = 0;
  int m_moreSize = 0;
  double m_moreWidth = 0;
  // The no_bar rule is "csd": no bar while the window decorates itself.
  bool m_bFollowsDecorationMode = false;
  bool m_bWantsServerDecorations = false;
  bool m_bTitleColorChanged = false;
  bool m_bLastEnabledState = false;
  bool m_bWindowHasFocus = false;
  std::optional<CHyprColor> m_bForcedBarColor;
  std::optional<CHyprColor> m_bForcedTitleColor;

  Time::steady_tp m_lastMouseDown{};

  PHLANIMVAR<CHyprColor> m_cRealBarColor;

  Vector2D cursorRelativeToBar();

  void renderPass(Render::CRenderContext &ctx, PHLMONITOR, float const &a);
  void renderBarTitle(const Vector2D &bufferSize, const float scale);
  SP<Render::ITexture> iconTexture(const float scale);
  bool refreshIcon();
  std::vector<SP<CAnarchyFloatingHyprBar>> coveredCards();
  void renderMore(Render::CRenderContext &ctx, const std::vector<SP<CAnarchyFloatingHyprBar>> &hidden, const CBox &barBox, const float scale, const float a);
  std::vector<SP<CAnarchyFloatingHyprBar>> tabs();
  // Moves the ones there is no room for out of the first list into the second.
  void fitTabs(std::vector<SP<CAnarchyFloatingHyprBar>> &shown, std::vector<SP<CAnarchyFloatingHyprBar>> &hidden);
  void renderTabs(Render::CRenderContext &ctx, const CBox &barBox, const float scale, const float a);
  std::string appName();
  float iconSize();
  Config::INTEGER barHeight() const;
  std::vector<SAnarchyFloatingHyprButton> &buttons() const;
  float iconSpace();
  void renderBarButtons(Render::CRenderContext &ctx, CBox *barBox, const float scale, const float a);
  void renderBarButtonsText(Render::CRenderContext &ctx, CBox *barBox, const float scale, const float a);
  void damageOnButtonHover();

  bool inputIsValid(const bool forCard = false);
  void onMouseButton(Event::SCallbackInfo &info, IPointer::SButtonEvent e);
  void onTouchDown(Event::SCallbackInfo &info, ITouch::SDownEvent e);
  void onTouchUp(Event::SCallbackInfo &info, ITouch::SUpEvent e);
  void onMouseMove(Vector2D coords);
  void onTouchMove(Event::SCallbackInfo &info, ITouch::SMotionEvent e);

  void handleDownEvent(Event::SCallbackInfo &info, std::optional<ITouch::SDownEvent> touchEvent);
  void handleUpEvent(Event::SCallbackInfo &info);
  std::string topEdgeShapeAt(PHLWINDOW window, const Vector2D &coords);
  bool startTopEdgeResize(Event::SCallbackInfo &info, PHLWINDOW window, const Vector2D &coords);
  void updateTopEdgeCursor();
  void clearTopEdgeCursor();
  void handleMovement();
  void keepTitlebarReachable();
  bool doButtonPress(Config::INTEGER barPadding, Config::INTEGER barButtonPadding, Config::INTEGER barHeight, Vector2D COORDS, bool BUTTONSRIGHT);

  CBox assignedBoxGlobal();

  CHyprSignalListener m_pMouseButtonCallback;
  CHyprSignalListener m_pTouchDownCallback;
  CHyprSignalListener m_pTouchUpCallback;

  CHyprSignalListener m_pTouchMoveCallback;
  CHyprSignalListener m_pMouseMoveCallback;

  std::string m_szLastTitle;
  std::string m_topEdgeShape;

  bool m_bDraggingThis = false;
  bool m_bTouchEv = false;
  bool m_bDragPending = false;
  bool m_bCancelledDown = false;
  int m_touchId = 0;

  // store hover state for buttons as a bitfield
  unsigned int m_iButtonHoverState = 0;

  // for dynamic updates
  int m_iLastHeight = 0;

  size_t getVisibleButtonCount(Config::INTEGER barButtonPadding, Config::INTEGER barPadding, const Vector2D &bufferSize, const float scale);

  friend class CAnarchyFloatingBarPassElement;
};
