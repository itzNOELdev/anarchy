import QtQuick

// Centered empty-state mark for columns, list and grid: uses the active icon
// set's `folder-empty` SVG template when available (Papercraft ships one),
// falling back to Stash's line glyphs for search, warnings, or sets without it.
Item {
    id: notice
    required property var folder
    property alias text: label.text
    property alias color: label.color
    // "folder" prefers the active icon set's `folder-empty` SVG; "search" and
    // "warning" use Stash's matching line glyphs.
    property string glyph: "folder"
    // Hide the redundant "Empty" word when the open empty-folder graphic
    // already says it; still show search/no-match/error/plugin messages.
    property bool showLabel: glyph !== "folder"

    readonly property int iconSize: Math.max(64, Math.min(520,
        Math.round(Math.min(width * 0.62, height * 0.56))))
    readonly property bool showMark: height >= Math.round(72 * theme.textScale) && width >= 64
    readonly property bool labelVisible: label.text.length > 0 && (!notice.showMark || notice.showLabel)
    readonly property string folderSvg: {
        if (glyph !== "folder")
            return ""
        void theme.iconRevision
        return theme.appIcon("folder-empty")
    }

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
        width: Math.max(0, notice.width - 24)
        spacing: 4

        Item {
            visible: notice.showMark
            width: notice.iconSize
            height: notice.iconSize
            anchors.horizontalCenter: parent.horizontalCenter

            Image {
                id: svgMark
                anchors.fill: parent
                visible: notice.folderSvg.length > 0 && status === Image.Ready
                source: notice.folderSvg
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                sourceSize: Qt.size(Math.min(1024, notice.iconSize * 2), Math.min(1024, notice.iconSize * 2))
                opacity: 0.72
            }

            Glyph {
                anchors.centerIn: parent
                visible: !svgMark.visible
                name: notice.glyph
                size: Math.round(notice.iconSize * 0.56)
                scaled: false
                stroke: 1.4
                opacity: 0.55
                color: notice.glyph === "warning" ? theme.red : theme.secondaryForeground
            }
        }

        StashText {
            id: label
            visible: notice.labelVisible
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            elide: Text.ElideRight
            maximumLineCount: 3
            size: Math.max(12, Math.min(16, Math.round(notice.iconSize * 0.06)))
            color: theme.secondaryForeground
        }
    }
}
