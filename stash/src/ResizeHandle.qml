import QtQuick

Rectangle {
    id: handle
    width: 1
    color: pointer.containsMouse || pointer.pressed || activeFocus ? theme.accent : Qt.alpha(theme.foreground, 0.12)
    property real position
    property bool canFit: false
    signal moved(real value)
    signal reset()
    signal fitRequested()

    Accessible.role: Accessible.Separator
    Accessible.name: qsTr("Column divider")

    Keys.onLeftPressed: (event) => {
        handle.moved(handle.position - (LayoutMirroring.enabled ? -16 : 16))
        event.accepted = true
    }
    Keys.onRightPressed: (event) => {
        handle.moved(handle.position + (LayoutMirroring.enabled ? -16 : 16))
        event.accepted = true
    }
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_R && event.modifiers === Qt.NoModifier) {
            handle.reset()
            event.accepted = true
        } else if (event.key === Qt.Key_F && event.modifiers === Qt.NoModifier && handle.canFit) {
            handle.fitRequested()
            event.accepted = true
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        anchors.leftMargin: -4
        anchors.rightMargin: -4
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.SplitHCursor
        hoverEnabled: true
        preventStealing: true
        // HoverHandler wins cursor arbitration over sibling FileRow HoverHandlers
        // inside Flickable/ListView columns on Qt 6 Wayland.
        HoverHandler { cursorShape: Qt.SplitHCursor }
        property real origin
        function offset(x) { return mapToItem(null, x, 0).x * (LayoutMirroring.enabled ? -1 : 1) }
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                dividerMenu.openAt(null, mapToItem(null, mouse.x, mouse.y))
                return
            }
            origin = offset(mouse.x) - handle.position
        }
        onPositionChanged: mouse => {
            if (pressed && (mouse.buttons & Qt.LeftButton))
                handle.moved(offset(mouse.x) - origin)
        }
        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                handle.reset()
        }
    }

    StashMenu {
        id: dividerMenu
        StashMenuItem {
            shown: handle.canFit
            text: qsTr("Fit to Names")
            onTriggered: handle.fitRequested()
        }
        StashMenuItem {
            text: qsTr("Reset Width")
            onTriggered: handle.reset()
        }
    }
}
