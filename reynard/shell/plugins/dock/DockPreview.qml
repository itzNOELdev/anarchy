pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One window in the dock's previews: its title over a picture of it, taken once
// as the previews come up. A window the compositor gives no picture of shows its
// app's icon.
Rectangle {
  id: card

  required property var modelData
  property string icon
  property bool matched: false
  property var matcher: null
  readonly property var toplevel: modelData ? modelData.toplevel : null
  readonly property int inset: Style.spacing.sm
  signal picked()

  radius: Style.cornerRadius
  color: cardMouse.containsMouse || closer.containsMouse ? Style.hoverFill : "transparent"

  Text {
    id: title
    x: card.inset * 2
    y: card.inset
    width: card.width - x * 2 - (closeMark.visible ? closeMark.width : 0)
    elide: Text.ElideRight
    textFormat: Text.PlainText
    text: card.toplevel ? card.toplevel.title : ""
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
  }

  Item {
    id: frame
    x: card.inset
    y: title.y + title.height + card.inset
    width: card.width - card.inset * 2
    height: card.height - y - card.inset

    ScreencopyView {
      id: picture
      anchors.centerIn: parent
      captureSource: card.toplevel
      constraintSize: Qt.size(frame.width, frame.height)
    }

    MatchedIcon {
      visible: !picture.hasContent
      anchors.centerIn: parent
      width: Math.min(parent.height, Style.space(48))
      height: width
      side: width * 2
      source: card.icon
      matched: card.matched
      matcher: card.matcher
    }
  }

  MouseArea {
    id: cardMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: function(event) {
      if (event.button === Qt.MiddleButton) card.toplevel.close()
      else card.picked()
    }
  }

  Text {
    id: closeMark
    visible: cardMouse.containsMouse || closer.containsMouse
    anchors.right: parent.right
    anchors.rightMargin: card.inset * 2
    anchors.verticalCenter: title.verticalCenter
    textFormat: Text.PlainText
    text: "\u{F0156}"
    color: closer.containsMouse ? Commons.Color.urgent : Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body

    MouseArea {
      id: closer
      anchors.fill: parent
      anchors.margins: -card.inset
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: card.toplevel.close()
    }
  }
}
