import QtQuick
import qs.Ui

BarWidget {
  id: root
  moduleName: "anarchy.menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\ue900"
    fontFamily: "anarchy"
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else if (!root.bar.shell || typeof root.bar.shell.toggle !== "function" || !root.bar.shell.toggle("anarchy.menu", JSON.stringify({ menu: "root" })))
        root.bar.run("anarchy-shell shell toggle anarchy.menu '{\"menu\":\"root\"}'")
    }
  }
}
