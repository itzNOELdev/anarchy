import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "anarchy.system-update"

  readonly property var updateService: bar && bar.shell ? bar.shell.firstPartyServiceFor("anarchy.system-update") : null
  readonly property bool updateAvailable: !!(updateService && updateService.updateAvailable)

  function runUpdate() {
    if (root.bar) root.bar.run("anarchy-launch-floating-terminal-with-presentation anarchy-update")
  }

  visible: updateAvailable
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\uf021"
    slotSize: Style.bar.statusSlot
    tooltipText: I18n.t("bar.pendingUpdates")
    onPressed: root.runUpdate()
  }
}
