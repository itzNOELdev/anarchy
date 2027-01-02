import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Stash 1.0

// Nonmodal Shelf drawer holding shared file references across normal Stash
// windows (Phase 8). Sits below the browser so Miller columns keep their full
// width, or opens as a compact collapsible overlay in short windows.
Rectangle {
    id: drawer

    readonly property var host: ApplicationWindow.window
    readonly property var targetPane: host ? host.activePane : null
    readonly property var targetBackend: targetPane ? targetPane.paneBackend : null
    readonly property var targetOps: targetPane ? targetPane.paneFileOps : null
    readonly property string destination: {
        const p = targetBackend ? targetBackend.path : ""
        return p.startsWith("/") ? p : ""
    }
    readonly property bool shortWindow: !!host && host.height < Math.round(560 * theme.textScale)
    readonly property bool shown: !chooser && typeof shelf !== "undefined" && !!shelf && shelf.open
    readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property real reveal: shown ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: drawer.animDuration; easing.type: Easing.OutCubic } }
    readonly property real visualHeight: Math.round(height * reveal)
    property string notice: ""
    property int selectedIndex: -1
    property var pendingMovePaths: []

    visible: shown || reveal > 0.01
    enabled: shown
    color: theme.background
    implicitHeight: shortWindow ? Math.min(Math.round(240 * theme.textScale), host.height - 80) : Math.round(188 * theme.textScale)
    transform: Translate { y: Math.round((1 - drawer.reveal) * drawer.height) }

    // Remove confirmed moved entries when the active pane's transfer finishes (8.4).
    Connections {
        target: drawer.targetOps
        function onJobFinished() {
            if (drawer.pendingMovePaths.length > 0 && typeof shelf !== "undefined" && shelf) {
                shelf.removeMoved(drawer.pendingMovePaths)
                drawer.pendingMovePaths = []
            }
        }
    }

    function closeDrawer() {
        if (typeof shelf !== "undefined" && shelf)
            shelf.open = false
        if (targetPane)
            targetPane.focusView()
    }

    function selectedPaths() {
        if (selectedIndex >= 0 && selectedIndex < shelf.count) {
            const p = shelf.allPaths()[selectedIndex]
            if (p)
                return [p]
        }
        return shelf.allPaths()
    }

    function runAction(kind) {
        notice = ""
        const res = shelf.resolveForAction(selectedPaths())
        const skipped = res.skipped || []
        const effective = res.effective || []
        if (effective.length === 0) {
            notice = skipped.length > 0
                ? qsTr("Skipped %1 unavailable item(s).").arg(skipped.length)
                : qsTr("No items to process.")
            return
        }
        if (skipped.length > 0)
            notice = qsTr("Skipped %1 unavailable item(s).").arg(skipped.length)
        else if ((res.overlaps || 0) > 0)
            notice = qsTr("%1 nested item(s) covered by a parent folder.").arg(res.overlaps)

        if (kind === "copy" && destination && targetOps) {
            targetOps.copyTo(effective, destination)
        } else if (kind === "move" && destination && targetOps) {
            pendingMovePaths = res.valid || effective
            targetOps.moveTo(effective, destination)
        } else if (kind === "compress" && targetOps) {
            targetOps.compress(effective)
        } else if (kind === "nearby" && targetPane) {
            targetPane.openNearby(effective)
        }
    }

    Keys.onEscapePressed: drawer.closeDrawer()

    DropArea {
        id: shelfDrop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: (drop) => {
            if (drop.hasUrls && typeof shelf !== "undefined" && shelf) {
                shelf.addUrls(drop.urls)
                drop.accept(Qt.LinkAction)
            }
        }
    }

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: 1
        color: shelfDrop.containsDrag ? theme.accent : Qt.alpha(theme.foreground, 0.14)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Glyph { name: "folder"; size: 15; color: theme.accent }
            StashText {
                text: qsTr("Shelf")
                font.weight: Font.DemiBold
                color: theme.brightForeground
            }
            StashText {
                size: 12
                color: theme.secondaryForeground
                text: typeof shelf !== "undefined" && shelf ? qsTr("(%1)").arg(shelf.count) : ""
            }
            StashText {
                visible: typeof shelf !== "undefined" && !!shelf && shelf.overlapCount > 0
                size: 11
                color: theme.yellow
                text: qsTr("· %1 overlapped").arg(shelf.overlapCount)
            }
            StashText {
                visible: typeof shelf !== "undefined" && !!shelf && shelf.invalidCount > 0
                size: 11
                color: theme.red
                text: qsTr("· %1 unavailable").arg(shelf.invalidCount)
            }
            Item { Layout.fillWidth: true }
            PlainButton {
                text: qsTr("Revalidate")
                focusPolicy: Qt.NoFocus
                onClicked: shelf.revalidate()
            }
            PlainButton {
                text: qsTr("Clear")
                focusPolicy: Qt.NoFocus
                enabled: typeof shelf !== "undefined" && !!shelf && shelf.count > shelf.pinnedCount
                onClicked: shelf.clearUnpinned()
            }
            IconButton {
                glyph: "close"
                glyphSize: 14
                implicitWidth: Math.round(26 * theme.textScale)
                implicitHeight: Math.round(26 * theme.textScale)
                text: qsTr("Close Shelf")
                onClicked: drawer.closeDrawer()
            }
        }

        // Concrete destination printed right above mutating actions (8.3).
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StashText {
                Layout.fillWidth: true
                size: 12
                elide: Text.ElideMiddle
                color: drawer.destination ? theme.secondaryForeground : theme.red
                text: drawer.destination
                    ? qsTr("Destination: %1").arg(drawer.destination)
                    : qsTr("Open a local folder to copy or move here")
            }
            PlainButton {
                text: qsTr("Copy Here")
                enabled: drawer.destination.length > 0 && shelf.count > 0
                onClicked: drawer.runAction("copy")
            }
            PlainButton {
                text: qsTr("Move Here")
                enabled: drawer.destination.length > 0 && shelf.count > 0
                onClicked: drawer.runAction("move")
            }
            PlainButton {
                text: qsTr("Compress")
                enabled: shelf.count > 0
                onClicked: drawer.runAction("compress")
            }
            PlainButton {
                text: qsTr("LocalSend")
                enabled: shelf.count > 0
                onClicked: drawer.runAction("nearby")
            }
        }

        StashText {
            visible: drawer.notice.length > 0
            Layout.fillWidth: true
            size: 11
            color: theme.yellow
            elide: Text.ElideRight
            text: drawer.notice
        }

        ListView {
            id: list
            objectName: "shelfList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: typeof shelf !== "undefined" ? shelf : null
            currentIndex: drawer.selectedIndex
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StashScrollBar { }
            Keys.onUpPressed: drawer.selectedIndex = Math.max(0, drawer.selectedIndex - 1)
            Keys.onDownPressed: drawer.selectedIndex = Math.min(list.count - 1, drawer.selectedIndex + 1)
            Keys.onDeletePressed: {
                if (drawer.selectedIndex >= 0 && drawer.selectedIndex < list.count)
                    shelf.remove(shelf.allPaths()[drawer.selectedIndex])
            }
            Keys.onReturnPressed: {
                if (drawer.selectedIndex >= 0 && drawer.selectedIndex < list.count && drawer.targetBackend)
                    drawer.targetBackend.showItem(shelf.allPaths()[drawer.selectedIndex])
            }

            delegate: Rectangle {
                id: row
                required property int index
                required property string path
                required property string name
                required property string displayPath
                required property string kind
                required property bool pinned
                required property string status
                required property string statusLabel
                required property bool overlapped

                width: list.width
                height: Math.round(28 * theme.textScale)
                radius: Math.min(4, theme.radius)
                color: drawer.selectedIndex === index ? Qt.alpha(theme.accent, 0.16)
                     : rowHover.hovered && InputMode.pointer ? Qt.alpha(theme.foreground, 0.06)
                     : "transparent"

                HoverHandler { id: rowHover }
                TapHandler {
                    onTapped: {
                        drawer.selectedIndex = row.index
                        list.forceActiveFocus()
                    }
                    onDoubleTapped: {
                        if (drawer.targetBackend)
                            drawer.targetBackend.showItem(row.path)
                    }
                }
                DragHandler {
                    target: null
                    enabled: row.status === "ok"
                    onActiveChanged: {
                        if (active && drawer.host && drawer.host.drags && drawer.targetOps) {
                            const paths = drawer.selectedIndex === row.index ? drawer.selectedPaths() : [row.path]
                            drawer.host.drags.start(drawer.targetOps.uriList(paths), "", Qt.point(0, 0))
                        }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 4
                    spacing: 8
                    Glyph {
                        name: row.status !== "ok" ? "warning" : row.kind === "folder" ? "folder" : "file"
                        size: 14
                        color: row.status !== "ok" ? theme.red : row.kind === "folder" ? theme.accent : theme.secondaryForeground
                    }
                    StashText {
                        text: row.name
                        elide: Text.ElideMiddle
                        color: row.status !== "ok" ? theme.red : theme.foreground
                    }
                    StashText {
                        Layout.fillWidth: true
                        size: 11
                        elide: Text.ElideMiddle
                        color: theme.secondaryForeground
                        text: row.displayPath
                    }
                    StashText {
                        visible: row.statusLabel.length > 0
                        size: 11
                        color: theme.red
                        text: row.statusLabel
                    }
                    StashText {
                        visible: row.overlapped && row.status === "ok"
                        size: 11
                        color: theme.yellow
                        text: qsTr("Covered")
                    }
                    IconButton {
                        glyph: "pin"
                        glyphSize: 12
                        implicitWidth: Math.round(22 * theme.textScale)
                        implicitHeight: Math.round(22 * theme.textScale)
                        active: row.pinned
                        text: row.pinned ? qsTr("Unpin") : qsTr("Pin reference")
                        onClicked: shelf.togglePin(row.path)
                    }
                    IconButton {
                        glyph: "back"
                        rotation: 90
                        glyphSize: 11
                        implicitWidth: Math.round(20 * theme.textScale)
                        implicitHeight: Math.round(22 * theme.textScale)
                        enabled: row.index > 0
                        text: qsTr("Move up")
                        onClicked: shelf.step(row.path, -1)
                    }
                    IconButton {
                        glyph: "forward"
                        rotation: 90
                        glyphSize: 11
                        implicitWidth: Math.round(20 * theme.textScale)
                        implicitHeight: Math.round(22 * theme.textScale)
                        enabled: row.index < list.count - 1
                        text: qsTr("Move down")
                        onClicked: shelf.step(row.path, 1)
                    }
                    IconButton {
                        glyph: "close"
                        glyphSize: 12
                        implicitWidth: Math.round(22 * theme.textScale)
                        implicitHeight: Math.round(22 * theme.textScale)
                        text: qsTr("Remove from Shelf")
                        onClicked: shelf.remove(row.path)
                    }
                }
            }
        }
    }
}
