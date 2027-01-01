pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import qs.Commons

// A popup that fades in with a tiny grow and leaves faster. Qt's `opened`, and
// the focus it hands back, wait for the transitions, so read `engaged` instead:
// true from the moment the popup starts opening until it starts closing.
Popup {
  id: popup

  property bool engaged: false

  transformOrigin: Popup.Top
  onAboutToShow: engaged = true
  onAboutToHide: {
    engaged = false
    var window = parent ? parent.Window.window : null
    if (window) Qt.callLater(function() { if (!popup.engaged) window.contentItem.forceActiveFocus(Qt.PopupFocusReason) })
  }

  enter: Transition {
    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Style.duration(Style.openDuration); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    NumberAnimation { property: "scale"; from: Style.closedScale; to: 1; duration: Style.duration(Style.openDuration); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }
  exit: Transition {
    NumberAnimation { property: "opacity"; to: 0; duration: Style.duration(Style.closeDuration); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    NumberAnimation { property: "scale"; to: Style.closedScale; duration: Style.duration(Style.closeDuration); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }
}
