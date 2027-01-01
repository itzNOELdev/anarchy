pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons

// One row in the lists Jill's card opens.
Rectangle {
  id: row

  property alias text: name.text
  // Before the name, from Reynard's icon font, and after it.
  property alias logo: mark.text
  property alias detail: side.text
  // The one in use.
  property bool marked: false
  // Where the keyboard is.
  property bool lit: false
  property color foreground: Commons.Color.menu.text
  property string fontFamily: Style.font.menuFamily
  signal picked()

  height: Style.spacing.popupRowHeight
  radius: Style.cornerRadius
  color: Util.alpha(foreground, lit ? 0.1 : over.containsMouse ? 0.05 : 0)

  Text {
    id: mark
    visible: text !== ""
    anchors.verticalCenter: parent.verticalCenter
    x: Style.space(10)
    width: Style.space(16)
    horizontalAlignment: Text.AlignHCenter
    textFormat: Text.PlainText
    color: row.foreground
    font.family: "reynard"
    font.pixelSize: Style.font.subtitle
  }
  Text {
    id: name
    anchors.verticalCenter: parent.verticalCenter
    x: mark.visible ? mark.x + mark.width + Style.space(9) : Style.space(10)
    width: end.x - x - Style.space(6)
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: row.foreground
    font.family: row.fontFamily
    font.pixelSize: Style.font.body
  }
  Row {
    id: end
    anchors.verticalCenter: parent.verticalCenter
    x: parent.width - width - Style.space(10)
    spacing: Style.space(8)
    Text {
      id: side
      visible: text !== ""
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      color: Util.alpha(row.foreground, 0.55)
      font.family: row.fontFamily
      font.pixelSize: Style.font.bodySmall
    }
    Text {
      visible: row.marked
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: String.fromCodePoint(0xF012C)
      color: Commons.Color.accent
      font.family: row.fontFamily
      font.pixelSize: Style.font.subtitle
    }
  }
  MouseArea {
    id: over
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: row.picked()
  }
}
