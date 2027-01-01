import QtQuick

// A folder springs open when files are held over it: after a second it's
// shown, so they can be dropped somewhere inside it, as in macOS's Finder.
// Its highlight blinks twice on the way, to show it's about to.
SequentialAnimation {
    id: spring

    // Files are over the folder, which would take them.
    required property bool held
    // Whether the folder's highlight for the drag shows: off in the blinks.
    property bool blink: true
    readonly property bool lit: theme.reduceMotion || !theme.openDuration || blink
    signal opened()

    running: held
    onStopped: blink = true

    PauseAnimation { duration: 700 }
    PropertyAction { target: spring; property: "blink"; value: false }
    PauseAnimation { duration: 75 }
    PropertyAction { target: spring; property: "blink"; value: true }
    PauseAnimation { duration: 75 }
    PropertyAction { target: spring; property: "blink"; value: false }
    PauseAnimation { duration: 75 }
    PropertyAction { target: spring; property: "blink"; value: true }
    PauseAnimation { duration: 75 }
    ScriptAction { script: spring.opened() }
}
