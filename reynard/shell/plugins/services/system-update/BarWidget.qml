pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "reynard.system-update"

  readonly property var updateService: bar && bar.shell ? bar.shell.firstPartyServiceFor("reynard.system-update") : null
  readonly property bool updateAvailable: !!(updateService && updateService.updateAvailable)

  function runUpdate() {
    if (root.bar) root.bar.run("reynard-launch-floating-terminal-with-presentation reynard-update")
  }

  present: updateAvailable
  // Long enough to see the arrows wind out and in.
  arrival.arrivalTime: 520
  arrival.leaveTime: 440
  arrival.button: button
  implicitWidth: arrival.implicitWidth
  implicitHeight: arrival.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: root.arrival
    arrival: root.arrival
    bar: root.bar
    iconComponent: Item {
      width: Style.bar.iconSize
      height: width

      Arrows {
        anchors.fill: parent
        journey: root.arrival.journey
        color: button.foreground
      }
    }
    slotSize: Style.bar.statusSlot
    tooltipText: I18n.t("bar.pendingUpdates")
    onPressed: root.runUpdate()
  }
}
