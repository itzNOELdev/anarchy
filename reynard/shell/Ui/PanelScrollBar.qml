pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons

// The scroll bar panels use. It is there whenever something is out of view,
// so a panel that had to be cut short says so, and never otherwise.
ScrollBar {
  id: root

  // A page that fits can still be a fraction of a pixel taller than its panel.
  policy: size < 0.99 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
  // Set here, or the Qt style in use brings its own.
  implicitWidth: Style.space(8)
  padding: Style.space(2)
  minimumSize: 0.12
  background: null

  contentItem: Rectangle {
    implicitWidth: Style.space(4)
    implicitHeight: Style.space(4)
    radius: Math.min(width / 2, Style.cornerRadius)
    color: Util.alpha(Commons.Color.popups.text, root.pressed ? 0.6 : root.hovered ? 0.45 : 0.25)
    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
  }
}
