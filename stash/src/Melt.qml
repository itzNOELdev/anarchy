import QtQuick

// Animate the surface only. Selection, focus and hit testing move to the
// new state immediately. Retarget an interrupted fade from its current value.
NumberAnimation {
    id: motion
    property real amount: 1
    property bool opening: true
    readonly property real zoom: theme.closedScale + (1 - theme.closedScale) * amount
    target: motion
    property: "amount"
    duration: theme.reduceMotion ? 0 : opening ? theme.openDuration : theme.closeDuration
    easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1]
    easing.type: opening ? Easing.Bezier : Easing.OutCubic
    onDurationChanged: if (!duration && running) complete()

    function change(show, start) {
        const current = running || start === undefined ? amount : start
        stop()
        opening = show
        to = show ? 1 : 0
        if (duration && current !== to) {
            amount = current
            restart()
        } else {
            amount = to
        }
    }
}
