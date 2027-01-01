pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons

// Unified segmented control row used for Power Profiles, DNS, Monitors,
// Resolution, Refresh Rate, Scale, Rotation, and Text Size.
Row {
  id: seg
  required property var theme
  // Array of strings OR objects { label, value, icon, sublabel }
  property var items: []
  property int currentIndex: -1
  property string currentValue: ""
  property int itemHeight: Style.space(30)
  property bool monospace: false
  signal selected(int index, var value, var item)

  width: parent ? parent.width : Style.space(340)
  spacing: Style.space(6)
  readonly property int count: items ? items.length : 0
  readonly property real pillW: count > 0 ? Math.floor((width - spacing * (count - 1)) / count) : width

  Repeater {
    model: seg.items
    delegate: Rectangle {
      id: segment
      required property var modelData
      required property int index
      readonly property bool isObj: modelData !== null && typeof modelData === "object"
      readonly property string itemVal: isObj ? String(modelData.value !== undefined ? modelData.value : modelData.label) : String(modelData)
      readonly property string itemLbl: isObj ? String(modelData.label !== undefined ? modelData.label : itemVal) : String(modelData)
      readonly property string itemIcon: isObj && modelData.icon ? String(modelData.icon) : ""
      readonly property bool isCurrent: seg.currentIndex >= 0
        ? (index === seg.currentIndex)
        : (seg.currentValue !== "" && itemVal.toLowerCase() === seg.currentValue.toLowerCase())

      width: seg.pillW
      height: seg.itemHeight
      radius: Math.min(seg.theme.radius, height / 2)
      color: isCurrent
        ? seg.theme.badgeOnFill
        : (segMouse.containsMouse ? seg.theme.cardHoverFill : Qt.rgba(seg.theme.fg.r, seg.theme.fg.g, seg.theme.fg.b, 0.06))
      border.width: isCurrent ? 0 : 1
      border.color: segMouse.containsMouse && !isCurrent ? seg.theme.cardHoverBorder : seg.theme.cardBorder

      Behavior on color { ColorAnimation { duration: Style.duration(110) } }

      RowLayout {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width - Style.space(8))
        spacing: Style.space(5)

        Text {
          visible: segment.itemIcon !== ""
          textFormat: Text.PlainText
          text: segment.itemIcon
          color: segment.isCurrent ? seg.theme.badgeOnText : seg.theme.fg
          font.family: seg.theme.fontFamily
          font.pixelSize: Style.font.bodySmall
          verticalAlignment: Text.AlignVCenter
          Layout.alignment: Qt.AlignVCenter
        }

        Text {
          textFormat: Text.PlainText
          text: segment.itemLbl
          color: segment.isCurrent ? seg.theme.badgeOnText : seg.theme.fg
          font.family: seg.monospace ? seg.theme.fontFamily : seg.theme.uiFontFamily
          font.pixelSize: Style.font.caption
          font.weight: segment.isCurrent ? Font.DemiBold : Font.Medium
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
          Layout.alignment: Qt.AlignVCenter
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
        }
      }

      MouseArea {
        id: segMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: seg.selected(segment.index, segment.itemVal, segment.modelData)
      }
    }
  }
}
