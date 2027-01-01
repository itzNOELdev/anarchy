pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import qs.Commons

// A panel's page, which scrolls only when the screen is too short for it. Its
// bar stands in the panel's own padding, `reach` past the content, so the
// content is as wide as it is without one.
Flickable {
  id: root

  property real reach: Style.space(10)

  anchors.fill: parent
  anchors.rightMargin: -reach
  contentWidth: width - reach
  clip: interactive
  boundsBehavior: Flickable.StopAtBounds
  flickableDirection: Flickable.VerticalFlick
  interactive: contentHeight > height + 0.5
  // What is cut off comes back once the page shrinks or the screen grows.
  onContentHeightChanged: settle()
  onHeightChanged: settle()

  function settle() { Util.clampContentY(root, contentY) }

  // The page's keys, and the row they last went to, which is brought into view.
  // A row under the pointer stays where it is, or the next one would slide
  // under the pointer and go too.
  property PanelKeyCatcher keys: null
  property Item lit: null

  Connections {
    target: root.keys
    function onMoveRequested() { Qt.callLater(root.reveal) }
  }

  function reveal() {
    if (!interactive || !lit) return
    const margin = Style.space(8)
    const top = lit.mapToItem(contentItem, 0, 0).y
    const bottom = top + lit.height + margin
    if (top - margin < contentY) Util.clampContentY(root, bottom < height ? 0 : top - margin)
    else if (bottom > contentY + height) Util.clampContentY(root, bottom - height)
  }

  ScrollBar.vertical: PanelScrollBar { }
}
