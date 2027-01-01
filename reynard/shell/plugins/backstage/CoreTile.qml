pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

// One core, filled as high as it is busy, or parked and empty but for Backstage's symbol.
Rectangle {
  id: root

  property real load: 0
  property bool parked: false
  property bool hasCursor: false
  property string symbol: ""
  property color foreground
  property color accent
  signal clicked()
  signal hovered()

  radius: Math.min(Style.cornerRadius, Style.space(5))
  color: Style.normalFillFor(foreground, accent)
  border.width: 1
  border.color: hasCursor ? accent : Qt.alpha(foreground, 0.22)
  Behavior on border.color { ColorAnimation { duration: Style.duration(60) } }

  Rectangle {
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: 1
    height: (parent.height - 2) * (root.parked ? 0 : Math.max(0, Math.min(1, root.load / 100)))
    radius: Math.max(0, root.radius - 1)
    color: Qt.alpha(root.foreground, 0.4)
    Behavior on height { NumberAnimation { duration: Style.duration(280); easing.type: Easing.OutCubic } }
  }
  Text {
    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.symbol
    font.family: "reynard"
    font.pixelSize: Math.min(Style.space(18), root.height * 0.5)
    color: root.foreground
    opacity: root.parked ? 0.45 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }
  }
  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onPositionChanged: root.hovered()
    onClicked: root.clicked()
  }
}
