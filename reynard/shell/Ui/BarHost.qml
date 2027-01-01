pragma ComponentBehavior: Bound
import QtQuick

// What a bar offers the widgets and panels on it. The bar itself and the
// limited one a third-party widget gets both build on this, and so does a
// third-party bar: widgets take no other kind.
//
// A bar fills in the properties and replaces the functions it has an answer
// for. QML functions can't be marked as overrides, so qmllint is told where.
Item {
  // The shell, or as much of it as the widget may use.
  property var shell: null

  property color foreground: "transparent"
  property color barForeground: "transparent"
  property color background: "transparent"
  property color urgent: "transparent"
  property string fontFamily: ""
  // "top", "bottom", "left" or "right".
  property string position: "top"
  property bool vertical: false
  property bool barHidden: false
  property bool sessionLocked: false
  property int barSize: 0
  property bool transparent: false
  property bool foregroundAnimationEnabled: true
  property bool traySectionDragActive: false
  property bool traySectionPopoutOpen: false
  // The panel that is open, or a marker for one the widget may not reach.
  property var activePopout: null
  property var clickTargets: []
  property var layoutConfig: ({})

  // How thick the bar is on a screen, as a camera notch can make it thicker.
  function barSizeFor(screenName) { return barSize }
  function showTooltip(target, text) { }
  function hideTooltip(target) { }
  function registerClickTarget(target) { }
  function unregisterClickTarget(target) { }
  function requestPopout(owner) { }
  function releasePopout(owner) { }
  function notePopoutCard(card) { }
  // Where the last panel's card stood, if it was in this owner's section.
  function popoutCardFor(owner) { return null }
  function popoutAlignOf(owner) { return "" }
  function switchPanelFrom(owner, direction) { return false }
  function targetBelongsToWindow(target, window) { return false }
  // Every live instance of a widget.
  function moduleWidgets(id) { return [] }
  function run(command) { }
}
