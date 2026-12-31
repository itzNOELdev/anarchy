import QtQuick
import qs.Commons
import qs.Commons as Commons

// A button in the corner of the lock screen that opens into its own list where
// it stands: its shape grows into the list, and back.
Rectangle {
  id: root

  property string label: ""
  property int labelSize: Style.font.heading
  // [{ glyph or code, text, chosen, note }]; a note is only read.
  property var rows: []
  property bool open: false
  // The row the arrow keys are on, -1 for none.
  property int row: -1
  property bool focused: false
  property int restWidth: 56
  readonly property int restHeight: 48
  readonly property int rowHeight: 48
  readonly property int pad: 8

  signal toggled()
  signal picked(int index)

  property real progress: open ? 1 : 0
  Behavior on progress {
    NumberAnimation { duration: Style.duration(root.open ? 220 : 160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }

  readonly property int listWidth: {
    var widest = 150
    for (var i = 0; i < rows.length; i++) widest = Math.max(widest, metrics.advanceWidth(rows[i].text) + 72)
    return Math.min(420, Math.ceil(widest)) + pad * 2
  }
  readonly property int listHeight: rows.length * rowHeight + Math.max(0, rows.length - 1) * 2 + pad * 2

  width: restWidth + (listWidth - restWidth) * progress
  height: restHeight + (listHeight - restHeight) * progress
  radius: Style.cornerRadius
  clip: true
  color: Util.alpha(Commons.Color.background, 0.72 + 0.24 * progress)
  border.width: focused && progress < 0.5 ? 2 : 0
  border.color: Commons.Color.lock.borderActive

  FontMetrics { id: metrics; font.family: Style.font.family; font.pixelSize: Style.font.title }

  Text {
    textFormat: Text.PlainText
    text: root.label
    anchors.right: parent.right
    anchors.rightMargin: (root.restWidth - width) / 2
    anchors.bottom: parent.bottom
    anchors.bottomMargin: (root.restHeight - height) / 2
    opacity: Math.max(0, 1 - root.progress * 2)
    color: Commons.Color.lock.text
    font.family: Style.font.family
    font.pixelSize: root.labelSize
  }

  MouseArea {
    anchors.fill: parent
    enabled: !root.open
    cursorShape: Qt.PointingHandCursor
    onClicked: root.toggled()
  }

  Column {
    objectName: "lockButtonList"
    x: root.pad
    anchors.bottom: parent.bottom
    anchors.bottomMargin: root.pad
    width: root.listWidth - root.pad * 2
    spacing: 2
    visible: root.progress > 0
    opacity: Math.max(0, root.progress * 2 - 1)

    Repeater {
      model: root.rows

      Rectangle {
        id: entry
        required property var modelData
        required property int index
        width: parent.width
        height: root.rowHeight
        radius: Math.max(0, Style.cornerRadius - 4)
        color: modelData.note ? "transparent"
          : Util.alpha(Commons.Color.lock.text, hover.containsMouse || root.row === index ? 0.14 : modelData.chosen ? 0.08 : 0)

        Text {
          textFormat: Text.PlainText
          x: 14
          width: 30
          anchors.verticalCenter: parent.verticalCenter
          text: entry.modelData.glyph || entry.modelData.code || ""
          color: entry.modelData.glyph ? Commons.Color.lock.text : Commons.Color.lock.placeholder
          font.family: Style.font.family
          font.pixelSize: entry.modelData.glyph ? Style.font.heading + 2 : Style.font.body
        }

        Text {
          textFormat: Text.PlainText
          x: 52
          width: parent.width - x - 10
          anchors.verticalCenter: parent.verticalCenter
          text: entry.modelData.text
          elide: Text.ElideRight
          color: entry.modelData.note ? Commons.Color.lock.placeholder : Commons.Color.lock.text
          font.family: Style.font.family
          font.pixelSize: Style.font.title
        }

        MouseArea {
          id: hover
          anchors.fill: parent
          enabled: root.open && !entry.modelData.note
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(entry.index)
        }
      }
    }
  }
}
