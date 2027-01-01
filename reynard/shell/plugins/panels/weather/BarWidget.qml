pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "reynard.weather"

  // The panel, which loads after the bar. Untyped, as naming its type would
  // compile it along with this widget.
  readonly property var forecast: panelLoader.item

  function injectPanel() {
    var target = forecast
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function refresh() {
    if (forecast && forecast.refresh) forecast.refresh()
  }

  function togglePanel() {
    if (forecast && forecast.toggle) forecast.toggle()
  }

  // Shape contract for shell.summon/hide/toggle routing (Bar.findPanelWidget
  // requires open/close/opened on the bar-widget root). Open maps to the
  // panel's hotkey path so summoning suppresses the center hover reveal,
  // matching what the old per-plugin IpcHandler did.
  readonly property bool opened: forecast ? forecast.opened === true : false

  function open() {
    if (forecast && forecast.openFromHotkey) forecast.openFromHotkey()
  }

  function close() {
    if (forecast && forecast.close) forecast.close()
  }

  // Forwarded so this widget can stand in for the panel as the bar's popout
  // identity: Bar.requestPopout prefers closeForPopoutSwitch over close, and
  // KeyboardPanel reads popoutSwitchClosing back off its owner.
  readonly property bool popoutSwitchClosing: forecast ? forecast.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (forecast) forecast.closeForPopoutSwitch()
  }

  readonly property string label: forecast ? forecast.label : ""
  // Kept to leave with.
  property string lastLabel: ""
  onLabelChanged: if (label !== "") lastLabel = label

  present: label !== ""
  arrival.button: button
  implicitWidth: arrival.implicitWidth
  implicitHeight: arrival.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  BarIconButton {
    id: button
    anchors.fill: root.arrival
    arrival: root.arrival
    bar: root.bar
    text: root.lastLabel
    slotSize: Style.bar.statusSlot
    // Tooltip suppressed because the panel is the detail view.
    tooltipText: ""

    onPressed: function(b) {
      if (!root.bar) return
      if (b === Qt.RightButton) Util.notify(root.forecast.status, "", "low")
      else if (b === Qt.MiddleButton) root.refresh()
      else root.togglePanel()
    }
  }
}
