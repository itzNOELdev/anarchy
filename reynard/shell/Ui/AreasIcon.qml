pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

// A set of areas for the Zones layout, as a picture of them. Each is x, y,
// width and height in shares of the whole, with ",over" on one that lies on
// another.
Item {
  id: root

  property string areas: ""
  property color color: "white"

  readonly property var list: areas.split(" ").filter(area => area).map(area => area.split(","))
  readonly property bool layered: list.some(area => area[4] === "over")

  Repeater {
    model: root.list

    // What another lies on is an outline, so that one can be told from it. The
    // edges are rounded to whole pixels rather than the sizes, which keeps the
    // gaps between them alike.
    Rectangle {
      required property var modelData
      readonly property bool over: modelData[4] === "over"
      readonly property int gap: Math.max(1, Math.round(Style.space(2)))
      readonly property int line: Math.max(1, Math.round(Style.space(1.5)))
      readonly property int startX: Math.round(modelData[0] * (root.width + gap))
      readonly property int startY: Math.round(modelData[1] * (root.height + gap))
      readonly property int endX: Math.round((Number(modelData[0]) + Number(modelData[2])) * (root.width + gap)) - gap
      readonly property int endY: Math.round((Number(modelData[1]) + Number(modelData[3])) * (root.height + gap)) - gap
      // One lying on another keeps clear of its outline.
      readonly property int clear: over ? line + Math.max(1, Math.round(Style.space(1))) : 0

      width: Math.max(over ? Style.space(6) : 1, endX - startX)
      height: Math.max(over ? Style.space(4) : 1, endY - startY)
      x: Math.max(clear, Math.min(root.width - clear - width, startX))
      y: Math.max(clear, Math.min(root.height - clear - height, startY))
      radius: 1
      color: root.layered && !over ? "transparent" : root.color
      border.width: root.layered && !over ? line : 0
      border.color: root.color
    }
  }
}
