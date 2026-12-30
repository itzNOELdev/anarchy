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

  present: updateAvailable
  // Long enough to see the arrows wind out and in.
  arrivalTime: 520
  leaveTime: 440
  implicitWidth: vertical ? button.implicitWidth : along(button.implicitWidth)
  implicitHeight: vertical ? along(button.implicitHeight) : button.implicitHeight

  BarIconButton {
    id: button
    x: root.vertical ? 0 : root.stand(width)
    y: root.vertical ? root.stand(height) : 0
    width: root.vertical ? root.width : implicitWidth
    height: root.vertical ? implicitHeight : root.height
    bar: root.bar
    iconComponent: Item {
      width: Style.bar.iconSize
      height: width

      Arrows {
        anchors.fill: parent
        journey: root.journey
        color: button.foreground
      }
    }
    slotSize: Style.bar.statusSlot
    interactive: root.present
    tooltipText: I18n.t("bar.pendingUpdates")
    onPressed: root.runUpdate()
  }
}
