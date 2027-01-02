import QtQuick
import QtQuick.Shapes

// Centered empty-state mark for columns, list and grid: a quiet Papercraft
// open-folder outline (or search/warning glyph) scaled proportionally to its
// container, with a calm caption underneath.
Item {
    id: notice
    required property var folder
    property alias text: label.text
    property alias color: label.color
    // "folder" draws the Papercraft open empty-folder outline; "search" and
    // "warning" reuse Stash's matching line glyphs.
    property string glyph: "folder"

    readonly property int iconSize: Math.max(48, Math.min(220,
        Math.round(Math.min(width * 0.44, height * 0.34))))
    readonly property bool showMark: height >= Math.round(80 * theme.textScale) && width >= 64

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

    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: notice.showMark ? -Math.round(notice.iconSize * 0.14) : 0
        width: Math.max(0, notice.width - 24)
        spacing: Math.max(8, Math.round(notice.iconSize * 0.16))

        Item {
            visible: notice.showMark
            width: notice.iconSize
            height: notice.iconSize
            anchors.horizontalCenter: parent.horizontalCenter

            // Papercraft-inspired open empty folder outline in theme tones.
            // Back wall stops cleanly at the front-flap seam (y=28) so no
            // strokes ever overlap or bleed through.
            Shape {
                id: emptyFolderMark
                visible: notice.glyph === "folder"
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real u: width / 64
                readonly property real strokeW: Math.max(1.2, Math.min(2.6, 1.5 * u))
                readonly property color line: Qt.alpha(theme.secondaryForeground, 0.55)
                readonly property color cavityFill: Qt.alpha(theme.foreground, 0.045)
                readonly property color frontFill: Qt.tint(theme.background, Qt.alpha(theme.foreground, 0.035))
                readonly property color shade: Qt.alpha(theme.foreground, 0.055)

                // Single soft offset paper shadow behind the whole silhouette.
                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillColor: emptyFolderMark.shade
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M9 21Q9 17 13 17H24Q25.5 17 26.5 18.5L29.5 22H49Q53 22 53 26V31H54Q57 31 57 34L53.5 49Q52.5 52 49 52H13Q9.5 52 8.5 49L5 34Q5 31 8 31H9Z" }
                }
                // Open back cavity fill (stops at y=28 seam).
                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillColor: emptyFolderMark.cavityFill
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M9 28V18Q9 14 13 14H24Q25.5 14 26.5 15.5L29.5 19H49Q53 19 53 23V28Z" }
                }
                // Open back folder outline (terminates cleanly at y=28).
                ShapePath {
                    strokeWidth: emptyFolderMark.strokeW
                    strokeColor: emptyFolderMark.line
                    fillColor: "transparent"
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M9 28V18Q9 14 13 14H24Q25.5 14 26.5 15.5L29.5 19H49Q53 19 53 23V28" }
                }
                // Subtle dashed hint inside the open cavity.
                ShapePath {
                    strokeWidth: Math.max(1.0, emptyFolderMark.strokeW * 0.78)
                    strokeColor: Qt.alpha(theme.secondaryForeground, 0.35)
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [3, 3]
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M21 24H41" }
                }
                // Solid-backed open front flap (no back lines show through).
                ShapePath {
                    strokeWidth: emptyFolderMark.strokeW
                    strokeColor: emptyFolderMark.line
                    fillColor: emptyFolderMark.frontFill
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M7 31Q7 28 10 28H54Q57 28 57 31L53.5 46Q52.5 49 49 49H13Q9.5 49 8.5 46Z" }
                }
                // Quiet pull-tab notch on the front flap, echoing Papercraft folders.
                ShapePath {
                    strokeWidth: Math.max(1.0, emptyFolderMark.strokeW * 0.85)
                    strokeColor: Qt.alpha(theme.secondaryForeground, 0.42)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M26 38H38" }
                }
            }

            Glyph {
                anchors.centerIn: parent
                visible: notice.glyph !== "folder"
                name: notice.glyph
                size: Math.round(notice.iconSize * 0.56)
                scaled: false
                stroke: 1.4
                opacity: 0.65
                color: notice.glyph === "warning" ? theme.red : theme.secondaryForeground
            }
        }

        StashText {
            id: label
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            elide: Text.ElideRight
            maximumLineCount: 3
            size: Math.max(12, Math.min(16, Math.round(notice.iconSize * 0.1)))
            color: theme.secondaryForeground
        }
    }
}
