import QtQuick
import QtQuick.Controls

// The folder as a list, and a tree, as in the Finder: name, size and date
// (the date, then the size, step aside in a narrow window), and an arrow on
// each folder that opens it in place, its items listed under it a level
// in. No headings: the sort menu and S sort it.
FileListView {
    id: list

    function select(row, keep) { selecting.select(row, keep) }
    function dirState() {
        return {
            selectedPaths: backend.folder.selectedPaths(),
            anchorPath: selecting.anchorPath,
            cursorPath: selecting.cursorPath,
            cursorRow: list.currentIndex,
            contentY: list.contentY
        }
    }
    function applyDirState(mem) {
        if (!mem)
            return false
        const paths = mem.selectedPaths || []
        const rows = paths.map(p => backend.folder.indexOfPath(p)).filter(r => r >= 0)
        let cursor = mem.cursorPath ? backend.folder.indexOfPath(mem.cursorPath) : -1
        if (cursor < 0 && typeof mem.cursorRow === "number" && backend.folder.count > 0)
            cursor = Math.max(0, Math.min(backend.folder.count - 1, mem.cursorRow))
        if (cursor < 0 && rows.length > 0)
            cursor = rows[0]
        selecting.select(cursor, false)
        if (rows.length > 0)
            backend.folder.selectRows(rows)
        if (mem.anchorPath) {
            const anchorRow = backend.folder.indexOfPath(mem.anchorPath)
            if (anchorRow >= 0)
                selecting.setAnchor(anchorRow)
        }
        if (typeof mem.contentY === "number" && mem.contentY >= 0) {
            list.forceLayout()
            const maxY = Math.max(0, list.contentHeight - list.height)
            list.contentY = Math.min(maxY, mem.contentY)
        }
        return true
    }
    // A click on empty space lets go of the cursor; the pane then keeps it
    // let go of through a re-read or a switch of view.
    signal cursorLetGo()
    function letGo() { selecting.letGo(); cursorLetGo() }
    function focusView() { forceActiveFocus() }
    // The preview's ↑ and ↓: the row above or below.
    function stepRow(direction) { direction < 0 ? decrementCurrentIndex() : incrementCurrentIndex() }
    // Where the keyboard's menu (Alt+Return) opens: beside the cursor's item.
    function menuAnchor() { return currentItem }

    // Rows grow with the pane's size step, as the grid's tiles do: their
    // height and picture, not the name and details.
    property real zoom: 1
    readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property bool zoomReady: false
    Component.onCompleted: Qt.callLater(() => { zoomReady = true })
    property real displayZoom: zoom
    Behavior on displayZoom { enabled: list.zoomReady; NumberAnimation { duration: list.animDuration; easing.type: Easing.OutCubic } }
    readonly property int rowHeight: Math.round(32 * displayZoom * theme.textScale)
    // The rows reflow, so bring the cursor's row back into view.
    onRowHeightChanged: Qt.callLater(() => { if (currentIndex >= 0) { forceLayout(); positionViewAtIndex(currentIndex, ListView.Contain) } })

    Selecting { id: selecting; view: list; pageStep: Math.max(1, Math.floor(list.height / list.rowHeight) - 1) }
    Keys.onPressed: (event) => selecting.handleKey(event)

    Band { view: list; rowHeight: list.rowHeight }

    // → opens the selected folder in place, and on one open already steps
    // to its first item; ← closes it, or steps out to the folder the item
    // is in, and from the top goes up a folder. Where nothing opens in
    // place (a search, Recents, the trash), → goes into the folder. Mirrored,
    // the other way round, with the reading direction. ⏎ or a double click
    // goes into a folder anywhere.
    function deeper() {
        const item = backend.folder.get(currentIndex)
        if (!item.isDir)
            return
        if (!backend.folder.expandable)
            backend.navigate(item.path)
        else if (!item.expanded)
            backend.folder.setExpanded(currentIndex, true)
        else if (currentIndex + 1 < count && backend.folder.get(currentIndex + 1).depth > item.depth)
            currentIndex = currentIndex + 1
    }
    function shallower() {
        const item = backend.folder.get(currentIndex)
        if (item.expanded)
            backend.folder.setExpanded(currentIndex, false)
        else if (item.depth > 0)
            currentIndex = backend.folder.parentRow(currentIndex)
        else
            backend.goUp()
    }
    Keys.onRightPressed: (event) => {
        if (!selecting.plain(event)) { event.accepted = false; return }
        LayoutMirroring.enabled ? shallower() : deeper()
    }
    Keys.onLeftPressed: (event) => {
        if (!selecting.plain(event)) { event.accepted = false; return }
        LayoutMirroring.enabled ? deeper() : shallower()
    }
    // A folder that couldn't be opened in place says why.
    Connections {
        target: backend.folder
        function onExpandFailed(message) { backend.showMessage(message) }
    }
    // Open folders close on going to another view; coming back, the list
    // starts closed.
    Component.onDestruction: backend.folder.collapseAll()

    // Right-click on an item (selecting it) or on empty space.
    signal contextMenu(var item, string folder, point at)
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => list.contextMenu(selecting.menuAt(point), backend.path, point.scenePosition)
    }

    focus: true
    // Arrow keys go through Selecting so Ctrl/Alt/Meta combos aren't taken by ListView.
    keyNavigationEnabled: false
    // No cursor of its own to start with: the pane puts it back where the
    // last view had it, and one on the first item would select that instead.
    currentIndex: -1
    highlightFollowsCurrentItem: false
    model: backend.folder
    // Sortable Git Status header shown only when Git mode is active in a repo (Phase 15.1).
    header: Rectangle {
        readonly property bool gitActive: typeof gitProvider !== "undefined" && !!gitProvider
                                          && gitProvider.enabled && gitProvider.currentRepoRoot.length > 0
        readonly property int targetHeight: Math.round(24 * theme.textScale)
        property real reveal: gitActive ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: list.animDuration; easing.type: Easing.OutCubic } }
        width: list.width
        height: Math.round(targetHeight * reveal)
        visible: gitActive || reveal > 0.01
        enabled: gitActive
        clip: true
        color: Qt.alpha(theme.lighterBackground, 0.5)
        Row {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: parent.targetHeight
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 12
            StashText {
                anchors.verticalCenter: parent.verticalCenter
                size: 11
                color: backend.folder.sortMode === "name" ? theme.accent : theme.secondaryForeground
                text: qsTr("Name")
                TapHandler { onTapped: backend.folder.sortMode = "name" }
            }
            StashText {
                anchors.verticalCenter: parent.verticalCenter
                size: 11
                color: backend.folder.sortMode === "git" ? theme.accent : theme.secondaryForeground
                text: qsTr("Git Status ↕")
                TapHandler { onTapped: backend.folder.sortMode = "git" }
            }
            StashText {
                anchors.verticalCenter: parent.verticalCenter
                size: 11
                color: backend.folder.sortMode === "size" ? theme.accent : theme.secondaryForeground
                text: qsTr("Size")
                TapHandler { onTapped: backend.folder.sortMode = "size" }
            }
            StashText {
                anchors.verticalCenter: parent.verticalCenter
                size: 11
                color: backend.folder.sortMode === "modified" ? theme.accent : theme.secondaryForeground
                text: qsTr("Modified")
                TapHandler { onTapped: backend.folder.sortMode = "modified" }
            }
        }
    }

    delegate: FileRow {
        searchContext: true
        width: list.width
        zoom: list.displayZoom
        detailed: true
        tree: backend.folder.expandable
        current: selected
        cursor: ListView.isCurrentItem && !selected
        onToggled: { list.forceActiveFocus(); backend.folder.setExpanded(index, !expanded) }
        onClicked: (modifiers) => { selecting.click(index, modifiers); list.forceActiveFocus() }
        onActivated: backend.open(path)
    }
}
