pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

BarIconButton {
  id: root

  property string moduleName: ""
  property var settings: ({})
  property string activeText: ""
  property string inactiveText: activeText
  property string activeTooltipText: ""
  property string inactiveTooltipText: activeTooltipText
  property var indicatorHost: null
  // An indicator that shouldn't be turned on from the bar, such as a remote
  // session or a passwordless security override, shows only while it is active,
  // never among the inactive ones a hover reveals.
  property bool revealWhenInactive: true
  readonly property bool inactiveRevealed: !active && revealWhenInactive && !!indicatorHost && indicatorHost.revealInactiveIndicators

  function extractData(raw) {
    return Util.parseModuleJson(raw)
  }

  // Turned on or off where it stands, it only brightens or dims. One on its
  // way out keeps the brightness it had.
  function syncIndicatorOpacity() {
    if (active) root.opacity = 1
    else if (inactiveRevealed) root.opacity = 0.45
    else if (!arrival || !arrival.shown) root.opacity = 0
  }

  Component.onCompleted: syncIndicatorOpacity()
  onActiveChanged: syncIndicatorOpacity()
  onBarChanged: syncIndicatorOpacity()
  onInactiveRevealedChanged: syncIndicatorOpacity()

  Connections {
    target: root.arrival
    function onGone() { root.syncIndicatorOpacity() }
  }

  visible: (active || revealWhenInactive || (arrival !== null && arrival.shown)) && (text !== "" || keepSpace)
  text: active ? activeText : inactiveText
  tooltipText: active ? activeTooltipText : inactiveTooltipText
  keepSpace: true
  dimmed: !active
  concealed: !active && !inactiveRevealed
  interactive: active || inactiveRevealed
  useActiveColor: false
  maintainIndicatorReveal: indicatorHost !== null
  revealHost: indicatorHost
  horizontalMargin: 5
  verticalPadding: 5
  fixedWidth: vertical ? -1 : Style.bar.statusSlot
  fixedHeight: vertical ? Style.bar.statusSlot : -1
}
