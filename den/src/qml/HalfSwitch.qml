import QtQuick
import QtQuick.Shapes

// Dark, Light or Auto, for themes that have both halves: the same switch, with
// the same pictures, as under a theme in the desktop's theme picker.
Rectangle {
    id: box
    property string value: "dark"
    readonly property var choices: [
        { value: "dark", text: qsTr("Dark") }, { value: "light", text: qsTr("Light") }, { value: "auto", text: qsTr("Auto") }]
    readonly property int place: Math.max(0, choices.findIndex(c => c.value === value))
    readonly property real cell: ui.s(84)

    signal picked(string value)

    implicitWidth: 3 * cell + ui.s(6)
    implicitHeight: ui.controlHeight
    radius: theme.radius
    color: ui.normalFill
    border.width: 1
    border.color: ui.normalBorder

    // Moon, sun, and a disc that is half of each.
    function drawing(choice) {
        if (choice === "light") {
            let rays = "M9 5.4 A3.6 3.6 0 1 1 9 12.6 A3.6 3.6 0 1 1 9 5.4 Z"
            for (let i = 0; i < 8; i++) {
                const x = Math.cos(i * Math.PI / 4), y = Math.sin(i * Math.PI / 4)
                const corner = (out, side) => (9 + out * x - side * y).toFixed(2) + " " + (9 + out * y + side * x).toFixed(2)
                rays += " M" + corner(5.6, -0.8) + " L" + corner(8.4, -0.8) + " L" + corner(8.4, 0.8) + " L" + corner(5.6, 0.8) + " Z"
            }
            return rays
        }
        if (choice === "auto")
            return "M9 1.4 A7.6 7.6 0 1 1 9 16.6 A7.6 7.6 0 1 1 9 1.4 Z M9 3.2 A5.8 5.8 0 0 0 9 14.8 Z"
        return "M7.2 1.8 A7.5 7.5 0 1 0 16.2 10.8 A6.2 6.2 0 0 1 7.2 1.8 Z"
    }

    Rectangle {
        x: ui.s(3) + box.place * box.cell
        y: ui.s(3)
        width: box.cell
        height: box.height - 2 * y
        radius: Math.max(0, theme.radius - ui.s(3))
        color: ui.accent
        Behavior on x { NumberAnimation { duration: ui.duration(180); easing.type: Easing.OutCubic } }
    }

    Row {
        x: ui.s(3)
        height: parent.height
        Repeater {
            model: box.choices
            Item {
                id: choice
                required property var modelData
                required property int index
                readonly property color ink: box.place === index ? theme.accentForeground : ui.fg
                width: box.cell
                height: box.height
                activeFocusOnTab: true
                Keys.onReturnPressed: box.picked(modelData.value)
                Keys.onSpacePressed: box.picked(modelData.value)
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.text
                Accessible.checked: box.place === index

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: ui.s(3)
                    radius: Math.max(0, theme.radius - ui.s(3))
                    color: "transparent"
                    border.width: choice.activeFocus ? 1 : 0
                    border.color: choice.ink
                }
                Row {
                    anchors.centerIn: parent
                    spacing: ui.s(6)
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: ui.s(15)
                        height: width
                        Shape {
                            width: 18
                            height: 18
                            scale: parent.width / 18
                            transformOrigin: Item.TopLeft
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: -1
                                fillColor: choice.ink
                                fillRule: ShapePath.OddEvenFill
                                PathSvg { path: box.drawing(choice.modelData.value) }
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: choice.modelData.text
                        color: choice.ink
                        font.family: ui.font
                        font.pixelSize: ui.body
                        textFormat: Text.PlainText
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: box.picked(choice.modelData.value) }
            }
        }
    }
}
