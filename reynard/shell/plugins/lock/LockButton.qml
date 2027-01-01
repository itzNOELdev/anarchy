pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons

// A square button in the corner of the lock screen. Pointed at, it widens to say
// what it does; pressed, it opens into its own list where it stands, or fills up
// before it does what can't be taken back, and is pressed again to stop that.
Rectangle {
  id: root

  property string label: ""
  property int labelSize: Style.font.heading
  // [{ glyph or code, text, chosen }].
  property var rows: []
  property bool open: false
  // The row the arrow keys are on, -1 for none.
  property int row: -1
  property bool focused: false
  // What it does, and what it says while it waits to do it.
  property string tip: ""
  property bool waiting: false
  property string waitingTip: ""
  // How long there is to stop it.
  readonly property int waitFor: 3000
  readonly property int restSize: 48
  readonly property int rowHeight: 48
  readonly property int pad: 8

  signal toggled()
  signal picked(int index)
  signal waited()

  property real progress: open ? 1 : 0
  Behavior on progress {
    NumberAnimation { duration: Style.duration(root.open ? 220 : 160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }

  // How far it has widened to its words, which stay while they go.
  readonly property bool telling: !open && (waiting || focused || (press.containsMouse && press.enabled))
  property string words: ""
  onTellingChanged: if (telling) words = waiting ? waitingTip : tip
  onWaitingChanged: if (telling) words = waiting ? waitingTip : tip
  onTipChanged: if (telling && !waiting) words = tip
  property real told: telling && words !== "" ? Math.ceil(metrics.advanceWidth(words)) + 18 : 0
  Behavior on told { NumberAnimation { duration: Style.duration(root.telling ? 220 : 180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
  // The width that stands beside it while its list is closed.
  readonly property real closedWidth: restSize + told

  property real filled: 0
  NumberAnimation {
    objectName: "lockButtonWait"
    target: root
    property: "filled"
    running: root.waiting
    from: 0
    to: 1
    duration: root.waitFor
    onFinished: root.waited()
  }

  readonly property int listWidth: {
    var widest = 150
    for (var i = 0; i < rows.length; i++) widest = Math.max(widest, metrics.advanceWidth(rows[i].text) + 72)
    return Math.min(420, Math.ceil(widest)) + pad * 2
  }
  readonly property int listHeight: rows.length * rowHeight + Math.max(0, rows.length - 1) * 2 + pad * 2

  width: closedWidth + (listWidth - closedWidth) * progress
  height: restSize + (listHeight - restSize) * progress
  radius: Style.cornerRadius
  clip: true
  color: Util.alpha(Commons.Color.background, 0.72 + 0.24 * progress)
  border.width: focused && progress < 0.5 ? 2 : 0
  border.color: Commons.Color.lock.borderActive

  FontMetrics { id: metrics; font.family: Style.font.family; font.pixelSize: Style.font.title }

  // Fills from its far edge to its picture, and fades where it got to.
  Rectangle {
    objectName: "lockButtonFill"
    width: parent.width * root.filled
    height: parent.height
    radius: parent.radius
    color: Util.alpha(Commons.Color.lock.text, 0.2)
    opacity: root.waiting ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
  }

  Text {
    objectName: "lockButtonTip"
    textFormat: Text.PlainText
    text: root.words
    anchors.right: parent.right
    anchors.rightMargin: root.restSize
    anchors.bottom: parent.bottom
    anchors.bottomMargin: (root.restSize - height) / 2
    opacity: Math.max(0, 1 - root.progress * 2) * Math.min(1, root.told / 60)
    color: Commons.Color.lock.text
    font.family: Style.font.family
    font.pixelSize: Style.font.title
  }

  Text {
    textFormat: Text.PlainText
    text: root.label
    anchors.right: parent.right
    anchors.rightMargin: (root.restSize - width) / 2
    anchors.bottom: parent.bottom
    anchors.bottomMargin: (root.restSize - height) / 2
    opacity: Math.max(0, 1 - root.progress * 2)
    color: Commons.Color.lock.text
    font.family: Style.font.family
    font.pixelSize: root.labelSize
  }

  MouseArea {
    id: press
    anchors.fill: parent
    enabled: !root.open
    hoverEnabled: true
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
        color: Util.alpha(Commons.Color.lock.text, hover.containsMouse || root.row === index ? 0.14 : modelData.chosen ? 0.08 : 0)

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
          color: Commons.Color.lock.text
          font.family: Style.font.family
          font.pixelSize: Style.font.title
        }

        MouseArea {
          id: hover
          anchors.fill: parent
          enabled: root.open
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(entry.index)
        }
      }
    }
  }
}
