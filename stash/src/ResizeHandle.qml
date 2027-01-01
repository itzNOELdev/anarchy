import QtQuick

Rectangle {
    id: handle
    width: 1
    color: pointer.containsMouse || pointer.pressed ? theme.accent : Qt.alpha(theme.foreground, 0.12)
    property real position
    signal moved(real value)
    signal reset()

    MouseArea {
        id: pointer
        anchors.fill: parent
        anchors.leftMargin: -4
        anchors.rightMargin: -4
        cursorShape: Qt.SplitHCursor
        hoverEnabled: true
        preventStealing: true
        property real origin
        function offset(x) { return mapToItem(null, x, 0).x * (LayoutMirroring.enabled ? -1 : 1) }
        onPressed: mouse => origin = offset(mouse.x) - handle.position
        onPositionChanged: mouse => { if (pressed) handle.moved(offset(mouse.x) - origin) }
        onDoubleClicked: handle.reset()
    }
}
