pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons

// Dark, Light or Auto, under the name of a theme that ships both halves, in
// that theme's own colors.
Rectangle {
  id: root

  property string value: "dark"
  property color outline: Commons.Color.muted
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  readonly property var choices: ["dark", "light", "auto"]
  readonly property int place: Math.max(0, choices.indexOf(value))
  readonly property int cell: 112

  signal picked(string value)

  implicitWidth: 3 * cell + 8
  implicitHeight: 40
  border.color: outline
  border.width: 1
  radius: Math.min(Style.cornerRadius, 12)

  function label(choice) {
    if (choice === "light") return Commons.I18n.t("imagePicker.light")
    if (choice === "auto") return Commons.I18n.t("imagePicker.auto")
    return Commons.I18n.t("imagePicker.dark")
  }

  // Moon, sun, and a disc that is half of each.
  function drawing(choice) {
    if (choice === "light") {
      let rays = "M9 5.4 A3.6 3.6 0 1 1 9 12.6 A3.6 3.6 0 1 1 9 5.4 Z"
      for (let i = 0; i < 8; i++) {
        const x = Math.cos(i * Math.PI / 4), y = Math.sin(i * Math.PI / 4)
        // A ray is a bar 1.6 wide from 5.6 to 8.4 out.
        const corner = function(out, side) { return (9 + out * x - side * y).toFixed(2) + " " + (9 + out * y + side * x).toFixed(2) }
        rays += " M" + corner(5.6, -0.8) + " L" + corner(8.4, -0.8) + " L" + corner(8.4, 0.8) + " L" + corner(5.6, 0.8) + " Z"
      }
      return rays
    }
    if (choice === "auto") return "M9 1.4 A7.6 7.6 0 1 1 9 16.6 A7.6 7.6 0 1 1 9 1.4 Z M9 3.2 A5.8 5.8 0 0 0 9 14.8 Z"
    return "M7.2 1.8 A7.5 7.5 0 1 0 16.2 10.8 A6.2 6.2 0 0 1 7.2 1.8 Z"
  }

  Rectangle {
    id: pill
    x: 4 + root.place * root.cell
    y: 4
    width: root.cell
    height: root.height - 8
    radius: Math.max(0, root.radius - 4)
    color: root.accent
    Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
  }

  Row {
    anchors.centerIn: parent

    Repeater {
      model: root.choices

      Item {
        id: choice
        required property string modelData
        required property int index
        readonly property color ink: root.place === index ? root.color : root.foreground
        width: root.cell
        height: pill.height

        Row {
          anchors.centerIn: parent
          spacing: 8

          Shape {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
              strokeWidth: -1
              fillColor: choice.ink
              fillRule: ShapePath.OddEvenFill
              PathSvg { path: root.drawing(choice.modelData) }
            }
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.label(choice.modelData)
            color: choice.ink
            font.pixelSize: Style.font.title
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(choice.modelData)
        }
      }
    }
  }
}
