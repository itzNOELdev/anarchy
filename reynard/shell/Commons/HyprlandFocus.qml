pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "FocusEvents.js" as FocusEvents

// Hyprland's activewindowv2 without the repeats it sends for each new title, for
// whatever asks Hyprland something when the focus moves.
Singleton {
  id: root

  signal moved()

  property var state: null

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (!event) return
      root.state = FocusEvents.next(root.state, String(event.name), String(event.data || ""))
      if (root.state.focused) root.moved()
    }
  }
}
