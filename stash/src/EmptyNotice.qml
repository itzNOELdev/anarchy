import QtQuick

// The notice shares the first row's position in column view. Let outgoing
// rows clear it before drawing the message, without delaying model updates.
StashText {
    id: notice
    required property var folder

    Connections {
        target: notice.folder
        function onRowsRemoved() {
            if (!notice.folder.count && !theme.reduceMotion && theme.closeDuration)
                reveal.restart()
        }
    }
    SequentialAnimation {
        id: reveal
        PropertyAction { target: notice; property: "opacity"; value: 0 }
        PauseAnimation { duration: theme.reduceMotion ? 0 : theme.closeDuration }
        NumberAnimation {
            target: notice
            property: "opacity"
            to: 1
            duration: theme.reduceMotion ? 0 : theme.openDuration
            easing.type: Easing.OutCubic
        }
    }
    onVisibleChanged: if (!visible && reveal.running) reveal.complete()
}
