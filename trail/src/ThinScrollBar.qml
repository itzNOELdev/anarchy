import QtQuick
import QtQuick.Controls

// There whenever there is more to see, thin at rest and wider under the
// pointer, like Den's.
ScrollBar {
    id: bar
    policy: size < 1 ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
    visible: size < 1
    minimumSize: 0.06
    padding: 2
    implicitWidth: 14
    hoverEnabled: true
    background: Item {}
    contentItem: Item {
        Rectangle {
            readonly property bool wide: bar.hovered || bar.pressed
            anchors.right: parent.right
            width: wide ? 8 : 4
            height: parent.height
            radius: width / 2
            color: Qt.alpha(theme.foreground, bar.pressed ? 0.55 : wide ? 0.4 : 0.22)
            Behavior on width { NumberAnimation { duration: theme.reduceMotion ? 0 : 120; easing.type: Easing.OutCubic } }
        }
    }
}
