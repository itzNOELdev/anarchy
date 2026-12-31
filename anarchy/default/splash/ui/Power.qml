import QtQuick

// The login screen's power button, which opens into its list where it stands,
// as the lock screen's does (shell/plugins/lock/LockButton.qml). The keys come
// from Splash.qml, which the keyboard belongs to: Down or Up opens it and moves
// along it, Enter picks, Escape closes.
Rectangle {
  id: power

  required property var colors
  required property string family
  property bool open: false
  // Somebody is still signed in, and turning it off would end what they have open.
  property bool inUse: false
  // The row the arrow keys are on, -1 for none.
  property int row: -1

  readonly property var rows: [
    { action: "suspend", text: "Sleep" },
    ...(inUse ? [] : [{ action: "reboot", text: "Restart" }, { action: "poweroff", text: "Shut Down" }]),
  ]
  readonly property int restSize: 40
  readonly property int rowHeight: 40
  property real progress: open ? 1 : 0

  signal picked(string action)

  Behavior on progress {
    NumberAnimation {
      duration: power.open ? 220 : 160
      easing.type: Easing.OutQuart
    }
  }

  onOpenChanged: row = -1

  // Whether a key was the list's.
  function handleKey(key) {
    if (key === Qt.Key_Down || key === Qt.Key_Up) {
      if (!open) open = true
      else if (row < 0) row = key === Qt.Key_Down ? 0 : rows.length - 1
      else row = (row + (key === Qt.Key_Down ? 1 : rows.length - 1)) % rows.length
      return true
    }
    if (!open) return false
    if (key === Qt.Key_Escape) {
      open = false
      return true
    }
    if ((key === Qt.Key_Return || key === Qt.Key_Enter) && row >= 0) {
      pick(row)
      return true
    }
    return false
  }

  function pick(index) {
    open = false
    picked(rows[index].action)
  }

  width: restSize + (168 - restSize) * progress
  height: restSize + (rows.length * rowHeight + 16 - restSize) * progress
  clip: true
  color: Qt.tint(colors.background, Qt.alpha(colors.foreground, 0.08 * progress))

  PowerIcon {
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: (power.restSize - height) / 2
    height: 18
    color: power.colors.foreground
    opacity: Math.max(0, 1 - power.progress * 2)
  }

  MouseArea {
    anchors.fill: parent
    enabled: !power.open
    onClicked: power.open = true
  }

  Column {
    x: 8
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 8
    visible: power.progress > 0
    opacity: Math.max(0, power.progress * 2 - 1)

    Repeater {
      model: power.rows

      Rectangle {
        id: entry
        required property var modelData
        required property int index

        width: 152
        height: power.rowHeight
        color: Qt.alpha(power.colors.foreground, hover.containsMouse || power.row === index ? 0.14 : 0)

        Text {
          x: 12
          anchors.verticalCenter: parent.verticalCenter
          text: entry.modelData.text
          textFormat: Text.PlainText
          font.family: power.family
          font.pixelSize: 16
          color: power.colors.foreground
        }

        MouseArea {
          id: hover
          anchors.fill: parent
          enabled: power.open
          hoverEnabled: true
          onClicked: power.pick(entry.index)
        }
      }
    }
  }
}
