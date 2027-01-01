pragma ComponentBehavior: Bound
import QtQuick
import qs.Ui

// The Reynard mark, which opens the menu.
//   attached - opens the menu against this button, not in the middle of the screen
BarWidget {
  id: root
  moduleName: "reynard.menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // U+F2000, the Reynard mark in the icon font (surrogate pair in UTF-16).
    text: "\udb88\udc00"
    fontFamily: "reynard"
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else if (!root.bar.shell || typeof root.bar.shell.toggle !== "function" || !root.bar.shell.toggle("reynard.menu", JSON.stringify({ menu: "root" })))
        root.bar.run("reynard-shell shell toggle reynard.menu '{\"menu\":\"root\"}'")
    }
  }
}
