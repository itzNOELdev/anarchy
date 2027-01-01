pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The box a list opens in, above the buttons of Jill's message box.
PhasedPopup {
  id: root

  property color foreground: Commons.Color.menu.text

  closePolicy: QQC.Popup.CloseOnPressOutsideParent
  focus: true
  transformOrigin: QQC.Popup.Bottom
  padding: Style.space(6)
  background: Rectangle {
    color: Commons.Color.menu.background
    border.width: 1
    border.color: Util.alpha(root.foreground, 0.2)
    radius: Style.cornerRadius
  }
}
