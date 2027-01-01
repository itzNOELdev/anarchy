pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.Commons

// The moving dots of something that is running. Put it in the Text that shows
// the message and give the Text this one's `text`: a message that ends in "…"
// counts from one dot to three and starts over, and any other passes through.
// The dots not showing are spaces, as wide as a dot in the shell's monospace
// fonts, so nothing shifts. With animations off all three stand still.
Item {
  id: root

  property string message: ""
  property int count: 3
  readonly property bool busy: message.endsWith("…")
  readonly property string text: busy
    ? message.slice(0, -1) + ".".repeat(count) + "\u00a0".repeat(3 - count) : message

  Timer {
    interval: 400
    repeat: true
    running: root.busy && root.visible && root.Window.visibility !== Window.Hidden && !Style.reduceMotion
    onTriggered: root.count = root.count % 3 + 1
    onRunningChanged: if (!running) root.count = 3
  }
}
