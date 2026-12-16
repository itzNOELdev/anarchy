pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui
import "." as Sniff

BarWidget {
  id: root
  moduleName: "anarchy.sniff"
  implicitWidth: vertical ? barSize : button.implicitWidth
  implicitHeight: vertical ? button.implicitHeight : barSize
  property bool opened: false
  property bool full: false
  property bool popoutSwitchClosing: false
  readonly property bool locked: !!bar?.sessionLocked
  onLockedChanged: if (locked) close()

  function open() { if (!locked) { full = true; opened = true } }
  function close() { opened = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(() => popoutSwitchClosing = false)
  }
  function togglePanel() { opened ? close() : open() }
  function showView(expanded) {
    if (locked) return
    if (opened && full === expanded) close()
    else { full = expanded; opened = true }
  }

  Sniff.Strings { id: catalog }
  ShellIpc {
    target: "anarchy.sniff"
    function open(): void { root.bar.shell.summon(root.moduleName, "{}") }
  }
  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰐰"
    fontSize: Style.font.heading
    tooltipText: I18n.t("sniff.tooltip")
    onPressed: mouseButton => root.showView(mouseButton === Qt.RightButton)
  }
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: loadedContent
    contentWidth: fittedContentWidth(Style.space(root.full ? 1060 : 370))
    contentHeight: fittedContentHeight(loadedContentHeight)
    onVisibleChanged: if (!visible && !open) contentRequested = false
    content: root.full ? manager : quick
  }
  Component {
    id: quick
    Sniff.QuickView {
      strings: catalog
      onExpand: root.open()
      onDismiss: root.close()
    }
  }
  Component {
    id: manager
    Sniff.Dashboard {
      onDismiss: root.close()
    }
  }
}
