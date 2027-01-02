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

    readonly property int iconSize: Math.max(36, Math.min(92,
        Math.round(Math.min(width * 0.34, height * 0.28, 72 * theme.textScale))))
    readonly property bool showMark: height >= Math.round(76 * theme.textScale) && width >= 64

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
            Shape {
                id: emptyFolderMark
                visible: notice.glyph === "folder"
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real u: width / 64
                readonly property color line: Qt.alpha(theme.secondaryForeground, 0.55)
                readonly property color softFill: Qt.alpha(theme.foreground, 0.04)
                readonly property color frontFill: Qt.alpha(theme.foreground, 0.025)
                readonly property color shade: Qt.alpha(theme.foreground, 0.06)

                // Soft hard-offset paper shadow matching Papercraft's feel.
                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillColor: emptyFolderMark.shade
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M10 18Q10 14 14 14H25L29 19H50Q54 19 54 23V48Q54 52 50 52H14Q10 52 10 48Z" }
                }
                // Back folder body and tab.
                ShapePath {
                    strokeWidth: Math.max(1.2, 1.8 * emptyFolderMark.u)
                    strokeColor: emptyFolderMark.line
                    fillColor: emptyFolderMark.softFill
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M9 16Q9 12 13 12H24Q25.5 12 26.5 13.5L29.5 17H49Q53 17 53 21V45Q53 49 49 49H13Q9 49 9 45Z" }
                }
                // Dashed hint inside the folder cavity showing nothing sits inside.
                ShapePath {
                    strokeWidth: Math.max(1.0, 1.5 * emptyFolderMark.u)
                    strokeColor: Qt.alpha(theme.secondaryForeground, 0.35)
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [3, 3]
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M20 24H42" }
                }
                // Open front flap angled slightly outward.
                ShapePath {
                    strokeWidth: Math.max(1.2, 1.8 * emptyFolderMark.u)
                    strokeColor: emptyFolderMark.line
                    fillColor: emptyFolderMark.frontFill
                    joinStyle: ShapePath.RoundJoin
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M7 31Q7 28 10 28H54Q57 28 57 31L53.5 46Q52.5 49 49 49H13Q9.5 49 8.5 46Z" }
                }
                // Quiet pull-tab notch on the front flap, echoing Papercraft folders.
                ShapePath {
                    strokeWidth: Math.max(1.0, 1.6 * emptyFolderMark.u)
                    strokeColor: Qt.alpha(theme.secondaryForeground, 0.4)
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    scale: Qt.size(emptyFolderMark.u, emptyFolderMark.u)
                    PathSvg { path: "M26 36H38" }
                }
            }

            Glyph {
                anchors.centerIn: parent
                visible: notice.glyph !== "folder"
                name: notice.glyph
                size: Math.round(notice.iconSize * 0.62)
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
            size: 12
            color: theme.secondaryForeground
        }
    }
}
