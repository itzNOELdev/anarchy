import QtQuick
import QtQuick.Controls
import Stash

// Columns, as in the macOS Finder: the folders on the way here from the
// root (~, another machine, or /), the current folder, and what's inside
// the selected subfolder. → goes into the selected folder, ← back out;
// clicking anywhere to the left jumps there.
// FocusScope keeps view.activeFocus while focus is in detailsColumn, so
// unloading detailsColumn on resize can restore focus to `here`.
FocusScope {
    id: view

    property alias currentIndex: here.currentIndex
    property real zoom: 1
    // Keep both the current folder and the selected folder's contents legible
    // in the narrower file chooser when enlarged text would otherwise push a
    // column out of view (#243), as long as two columns still fit a readable row.
    readonly property int columnWidth: {
        const preferred = Math.round(260 * theme.textScale)
        if (typeof chooser === "undefined" || !chooser || view.width <= 1)
            return preferred
        const minReadable = 172 + Math.round(20 * zoom * theme.textScale) + Math.round(14 * theme.textScale)
        const half = Math.floor((view.width - 1) / 2)
        if (half >= minReadable)
            return Math.min(preferred, half)
        return Math.min(preferred, Math.max(minReadable, Math.floor(view.width)))
    }
    readonly property int columnStep: columnWidth + 1

    readonly property int rowHeight: Math.round(32 * zoom * theme.textScale)
    function keepCurrentInView() {
        if (here.currentIndex >= 0) {
            here.forceLayout()
            here.positionViewAtIndex(here.currentIndex, ListView.Contain)
        }
    }
    // The rows reflow, so bring the cursor's row back into view, as the list does.
    onRowHeightChanged: Qt.callLater(keepCurrentInView)
    // Reserve a readable trailing slot even before a click. The last list
    // borrows it while empty, so text gets the space without moving the cursor.
    readonly property int minimum: Math.max(typeof chooser !== "undefined" && chooser ? 0 : Math.round(204 * theme.textScale),
        172 + Math.round((20 * zoom + 14) * theme.textScale))
    readonly property int minDetailsWidth: Math.round(300 * theme.textScale)
    readonly property bool hasDetails: !!detailsPane && width >= minimum + 1 + minDetailsWidth
    readonly property int slot: promoted === backend.path && !selected.path ? 0
        : hasDetails ? minDetailsWidth : width >= 2 * minimum + 1 ? minimum : 0
    readonly property int capacity: Math.max(1, Math.floor((width - slot + (slot ? 0 : 1)) / (minimum + 1)))
    // Keep a promoted column under the pointer until navigating elsewhere.
    property string promoted: ""
    property int priorFirst: 0
    property var priorEdges: []
    function promote(folder) {
        priorFirst = Math.min(first, Math.floor(logicalFrom() / columnStep))
        priorEdges = edges
        promoted = folder
    }
    onWidthChanged: promoted = ""
    readonly property int first: Math.max(hidden, trail.count + 1 - capacity,
        promoted === backend.path ? Math.min(priorFirst, trail.count) : 0)
    readonly property int countShown: Math.max(1, trail.count + 1 - first)
    readonly property int stripWidth: Math.round(28 * theme.textScale)
    readonly property int strips: Math.max(0, Math.min(3, first - hidden,
        Math.floor((width - slot - countShown * (minimum + 1)) / stripWidth)))
    readonly property bool showInside: selected.isDir === true && slot > 0
    readonly property bool trailing: showInside || detailsColumn.active
    readonly property var host: ApplicationWindow.window
    // Deliberate hover peek state (Phase 7.3.5): never commits history,
    // changes selection, or moves the paste destination. Loaded lazily only
    // when hoverPeek is enabled and active so idle trees stay untouched.
    property string peekPath: ""
    property real peekY: 0
    function cancelPeek() {
        peekTimer.stop()
        peekPath = ""
    }
    Timer {
        id: peekTimer
        interval: 450
        property string pendingPath: ""
        property real pendingY: 0
        onTriggered: {
            if (view.host && view.host.hoverPeek && pendingPath) {
                view.peekPath = pendingPath
                view.peekY = pendingY
            }
        }
    }
    readonly property string layoutKey: countShown + (slot ? "-preview" : "-plain")
    readonly property var ratios: host && host.columnRatios ? host.columnRatios[layoutKey] || [] : []
    // Boundary positions in logical pixels, relative to the first full column.
    readonly property var edges: {
        const room = Math.floor(flick.width)
        const total = countShown + (slot ? 1 : 0)
        const result = [0]
        for (let i = 1; i < total; ++i) {
            const max = room - (countShown - i) * (minimum + 1) - slot + (slot ? 0 : 1)
            const preferred = promoted === backend.path && i < countShown && priorEdges[i]
                ? priorEdges[i] : Math.round(room * i / total)
            const wanted = ratios[i - 1] ? Math.round(ratios[i - 1] * room) : preferred
            result.push(Math.min(max, Math.max(result[i - 1] + minimum + 1, wanted)))
        }
        result.push(room)
        return result
    }
    function resizeEdge(i, value) {
        if (!host || !host.columnRatios || i <= 0 || i >= edges.length - 1) return
        const updated = Object.assign({}, host.columnRatios)
        if (value === undefined) {
            delete updated[layoutKey]
        } else {
            const nextMin = i === countShown ? slot : minimum + (slot || i + 1 < countShown ? 1 : 0)
            const at = Math.max(edges[i - 1] + minimum + 1, Math.min(edges[i + 1] - nextMin, value))
            const saved = edges.slice(1, -1).map(x => x / flick.width)
            saved[i - 1] = at / flick.width
            updated[layoutKey] = saved
        }
        host.columnRatios = updated
    }
    FontMetrics {
        id: rowFontMetrics
        font.family: theme.fontFamily
        font.pixelSize: Math.round(14 * theme.textScale)
    }
    // Fit divider `i` to a bounded sample of the loaded column to its left,
    // keeping enough room for the active column (7.3.4).
    function fitEdge(i) {
        if (i <= 0 || i >= edges.length - 1)
            return
        let model = null
        if (i === countShown) {
            model = backend.folder
        } else {
            const ancestorIdx = first + i - 1
            const colItem = ancestors.itemAt(ancestorIdx)
            model = colItem && colItem.columnModel ? colItem.columnModel : null
        }
        if (!model || model.count === 0) {
            resizeEdge(i)
            return
        }
        const limit = Math.min(model.count, 80)
        let widest = 0
        for (let r = 0; r < limit; ++r) {
            const name = model.get(r).name || ""
            const w = rowFontMetrics.advanceWidth(name)
            if (w > widest) widest = w
        }
        const chrome = 14 + Math.round(20 * zoom * theme.textScale) + 12 + 16 + 14 + 8
        const desired = edges[i - 1] + Math.ceil(widest) + chrome
        resizeEdge(i, desired)
    }
    // One locked reference ancestor per tab (7.3.6). Auto-unlocks when leaving its branch.
    readonly property string lockedAncestor: typeof tabs !== "undefined" && !!tabs ? tabs.lockedAncestor(backend.pageId) : ""
    function toggleLockAncestor(path) {
        if (typeof tabs === "undefined" || !tabs || !path)
            return
        tabs.setLockedAncestor(backend.pageId, lockedAncestor === path ? "" : path)
    }
    function dirState() {
        return {
            selectedPaths: backend.folder.selectedPaths(),
            anchorPath: selecting.anchorPath,
            cursorPath: selecting.cursorPath,
            cursorRow: here.currentIndex,
            contentY: here.contentY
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
            here.forceLayout()
            const maxY = Math.max(0, here.contentHeight - here.height)
            here.contentY = Math.min(maxY, mem.contentY)
        }
        return true
    }
    readonly property int detailsWidth: slot ? Math.max(0, flick.width - edges[countShown]) : 0
    onEdgesChanged: revealEnd()
    Melt { id: columnsMotion }
    Melt { id: previewMotion }
    opacity: columnsMotion.amount
    // A layout breakpoint gets a single transition. Dragging within a
    // breakpoint and following the pointer keep synchronous geometry.
    onFirstChanged: {
        revealEnd()
        columnsMotion.change(true, 0.5)
    }
    onStripsChanged: columnsMotion.change(true, 0.5)
    onTrailingChanged: {
        if (trailing)
            previewMotion.change(true, 0)
        else
            columnsMotion.change(true, 0.65)
    }
    onColumnStepChanged: revealEnd()
    // The pane whose selected file the details column describes.
    property var detailsPane: null
    readonly property var details: detailsColumn.item

    property bool selectingPicked: false
    property var pendingBand: null
    function select(row, keep) {
        if (pendingBand) {
            const band = pendingBand
            pendingBand = null
            if (backend.path === band.folder) {
                const rows = band.paths.map(p => backend.folder.indexOfPath(p)).filter(r => r >= 0)
                if (rows.length > 0) {
                    lastPickedPath = ""
                    selecting.select(rows[0], false)
                    backend.folder.selectRows(rows)
                    return
                }
            }
        }
        const picked = row >= 0 && lastPickedPath.length > 0 && backend.folder.get(row).path === lastPickedPath
        if (!picked)
            lastPickedPath = ""
        selectingPicked = picked
        selecting.select(row, keep)
        selectingPicked = false
    }
    signal cursorLetGo()
    function letGo() { lastPickedPath = ""; pendingBand = null; selecting.letGo(); cursorLetGo() }

    Selecting { id: selecting; view: here; pageStep: Math.max(1, Math.floor(here.height / view.rowHeight) - 1) }
    function focusView() { here.forceActiveFocus() }
    // The preview's ↑ and ↓: the row above or below in the current column.
    function stepRow(direction) { direction < 0 ? here.decrementCurrentIndex() : here.incrementCurrentIndex() }
    function menuAnchor() { return here.currentItem }

    // Every column has a menu: on an item there, or on the column's folder.
    signal contextMenu(var item, string folder, point at)

    readonly property var crumbs: backend.crumbs

    // The folders on the way here, kept as a list model that is only trimmed
    // and extended: moving one folder deeper or back out adds or drops one
    // column, and the rest stay as they are instead of reloading (which
    // flashed).
    ListModel { id: trail }
    // How many of the folders on the way here are scrolled out of sight to
    // the left: a place picked in the sidebar is the first column shown,
    // with the folders above it there to scroll back to. Going up past it
    // shows what's above again.
    property int hidden: 0
    property string startingAt: ""
    property string lastPath: ""
    property bool syncingTrail: false
    property bool revealing: false
    property bool pendingReveal: false
    property real lastFrom: 0
    function startAt(path) {
        startingAt = path
        if (backend.path === path)
            started()
    }
    function started() {
        startingAt = ""
        hidden = trail.count
        revealEnd()
    }
    function syncTrail() {
        syncingTrail = true
        const want = []
        for (let i = 0; i + 1 < crumbs.length; ++i)
            want.push({ path: crumbs[i].path, next: crumbs[i + 1].name })
        let same = 0
        while (same < trail.count && same < want.length && trail.get(same).path === want[same].path)
            ++same
        const navigated = same !== trail.count || same !== want.length || lastPath !== backend.path
        if (promoted !== backend.path) promoted = ""
        lastPath = backend.path
        // Somewhere else altogether (another drive, /) starts from its top.
        if (same === 0) {
            hidden = 0
        }
        // Columns that stay may now point at a different next folder.
        for (let i = 0; i < same; ++i)
            if (trail.get(i).next !== want[i].next)
                trail.setProperty(i, "next", want[i].next)
        if (trail.count > same)
            trail.remove(same, trail.count - same)
        for (let i = same; i < want.length; ++i)
            trail.append(want[i])
        hidden = Math.min(hidden, trail.count)
        const startedNow = startingAt.length > 0 && backend.path === startingAt
        if (startedNow) {
            startingAt = ""
            hidden = trail.count
        }
        syncingTrail = false
        if (startedNow || navigated) {
            if (backend.navigating)
                pendingReveal = true
            else
                revealEnd()
        }
    }
    onCrumbsChanged: syncTrail()
    Component.onCompleted: syncTrail()
    // Held steady while Backend::go() updates folder and breadcrumbs so
    // insideFolder and PreviewPane never flash on a transient row 0.
    property var selected: ({})
    // Value-compared key so background folder-count reloads on the same item
    // don't re-trigger reveal, and clearing selection leaves columns still.
    readonly property string selectedKey: (selected.path ?? "") + (selected.isDir === true ? "/" : "")
    onSelectedKeyChanged: {
        if (selected.path && !pendingReveal)
            revealEnd()
        if (selected.path)
            previewMotion.change(true, 0)
    }
    Binding {
        target: view
        property: "selected"
        when: !backend.navigating
        restoreMode: Binding.RestoreNone
        value: {
            backend.folder.count
            return here.currentIndex >= 0 ? backend.folder.get(here.currentIndex) : ({})
        }
    }
    Connections {
        target: backend
        function onNavigatingChanged() {
            if (!backend.navigating && view.pendingReveal) {
                view.pendingReveal = false
                view.revealEnd()
            }
        }
    }

    // A hidden ancestor needs no listing until it is near the viewport.
    // Once shown, keep its model and scroll position just as before.
    function loadColumns() {
        if (syncingTrail || backend.navigating || flick.width <= 0)
            return
        const from = logicalFrom()
        for (let i = 0; i < ancestors.count; ++i) {
            const column = ancestors.itemAt(i)
            if (!column || column.shown) continue
            const start = i < first ? i * columnStep : first * columnStep + edges[i - first]
            if (i >= first || (start + columnWidth > from - columnWidth && start < from + flick.width + columnWidth))
                column.shown = true
        }
    }

    function currentFrom() {
        const most = Math.max(0, flick.contentWidth - flick.width)
        return view.LayoutMirroring.enabled ? Math.max(0, most - flick.contentX) : Math.max(0, flick.contentX)
    }
    function logicalFrom() {
        return view.LayoutMirroring.enabled ? view.lastFrom : currentFrom()
    }
    function syncMirroredX(from) {
        revealing = true
        const most = Math.max(0, flick.contentWidth - flick.width)
        flick.contentX = Math.max(0, Math.min(most, most - from))
        revealing = false
    }
    function revealEnd() {
        if (syncingTrail || revealing || backend.navigating || flick.width <= 0)
            return
        revealing = true
        lastFrom = first * columnStep
        flick.contentX = view.LayoutMirroring.enabled ? 0 : lastFrom
        revealing = false
        loadColumns()
    }
    LayoutMirroring.onEnabledChanged: Qt.callLater(view.revealEnd, true)
    function enter() {
        if (view.selected.isDir && (insideFolder.loading || insideFolder.count > 0 || insideFolder.error.length > 0))
            backend.navigate(view.selected.path)
    }
    // Remembers an item just clicked in an ancestor or preview column so a
    // second tap at the same spot within the double-click interval still opens
    // it — even after that column becomes `here` (replacing the delegate) or
    // scrolls horizontally to make room for its preview column.
    property string lastPickedPath: ""
    property double lastPickedAt: 0
    property point lastPickedPos: Qt.point(0, 0)
    function nearLastPick(scenePos) {
        return Math.hypot(scenePos.x - lastPickedPos.x, scenePos.y - lastPickedPos.y)
            <= Math.max(Qt.styleHints.mouseDoubleClickDistance, 1)
    }
    function resumeDoubleClick(modifiers, scenePos) {
        if (modifiers !== Qt.NoModifier || !lastPickedPath)
            return false
        const withinTime = Date.now() - lastPickedAt <= Qt.styleHints.mouseDoubleClickInterval
        if (!withinTime || !nearLastPick(scenePos))
            return false
        const target = lastPickedPath
        lastPickedPath = ""
        here.forceActiveFocus()
        backend.open(target)
        return true
    }
    function pickItem(path, modifiers, scenePos) {
        if (resumeDoubleClick(modifiers, scenePos))
            return
        pendingBand = null
        here.forceActiveFocus()
        promote(path.slice(0, path.lastIndexOf("/")) || "/")
        backend.showItem(path)
        lastPickedPath = path
        lastPickedAt = Date.now()
        lastPickedPos = scenePos
    }
    function pickItems(folder, paths) {
        if (!folder || paths.length === 0)
            return
        // Guard against stale rows left on screen while a slow uncached preview loads.
        const prefix = folder.endsWith("/") ? folder : folder + "/"
        const inFolder = paths.filter(p => p.startsWith(prefix) && p.indexOf("/", prefix.length) < 0)
        if (inFolder.length === 0)
            return
        lastPickedPath = ""
        pendingBand = inFolder.length > 1 ? { folder: folder, paths: inFolder } : null
        here.forceActiveFocus()
        backend.showItem(inFolder[0])
        if (backend.path !== folder)
            pendingBand = null
    }
    function focusFolder(folder, modifiers, scenePos) {
        if (scenePos && resumeDoubleClick(modifiers, scenePos))
            return
        if (!folder)
            return
        lastPickedPath = ""
        pendingBand = null
        here.forceActiveFocus()
        if (scenePos) promote(folder)
        backend.navigate(folder, false)
        // Clear stale selection immediately only if navigation actually moved
        // to `folder` (prevents flashing while an uncached folder loads without
        // wiping the current selection if `folder` is no longer accessible).
        if (backend.path === folder && (here.currentIndex >= 0 || backend.folder.selectedCount > 0)) {
            backend.folder.clearSelection()
            view.letGo()
        }
    }

    component Separator: ResizeHandle {
        required property int boundary
        height: row.height
        z: 3
        position: view.edges[boundary] || 0
        enabled: boundary > 0
        canFit: boundary > 0
        onMoved: value => view.resizeEdge(boundary, value)
        onReset: view.resizeEdge(boundary)
        onFitRequested: view.fitEdge(boundary)
    }
    // Files dropped in a column land in the folder it shows. It lies over
    // the whole column, under its items, rather than in the list's content,
    // which ends at its last item.
    component ColumnDrop: FolderDrop {
        parent: items
        anchors.fill: parent
        z: -1
        onContentDropped: (folder, kind, suggestedName, payload) => {
            if (view.detailsPane && view.detailsPane.openContentDrop)
                view.detailsPane.openContentDrop(folder, kind, suggestedName, payload)
        }
    }
    // Clicking empty space below the items in an ancestor column focuses that
    // folder with no selection. Placed on the column under its items so empty
    // folders and space past the last row are covered.
    component ColumnEmptyClick: MouseArea {
        required property ListView items
        required property string folder
        property point pressPos
        property bool dragged: false
        parent: items
        anchors.fill: parent
        z: -1
        acceptedButtons: Qt.LeftButton
        onPressed: (mouse) => {
            if (items.indexAt(mouse.x + items.contentX, mouse.y + items.contentY) >= 0) {
                mouse.accepted = false
                return
            }
            pressPos = Qt.point(mouse.x, mouse.y)
            dragged = false
        }
        onPositionChanged: (mouse) => {
            if (Math.hypot(mouse.x - pressPos.x, mouse.y - pressPos.y) >= Qt.styleHints.startDragDistance)
                dragged = true
        }
        onClicked: (mouse) => {
            if (!dragged)
                view.focusFolder(folder, mouse.modifiers, mapToItem(null, mouse.x, mouse.y))
        }
    }
    // Where the first item would be, lined up with the names.
    component ColumnEmpty: EmptyNotice {
        readonly property int nameInset: 14 + Math.round(20 * view.zoom * theme.textScale) + 12
        x: LayoutMirroring.enabled ? parent.width - width - nameInset : nameInset
        y: 8
        width: Math.max(0, parent.width - nameInset - 14)
        horizontalAlignment: Text.AlignLeft
        wrapMode: Text.Wrap
        color: theme.secondaryForeground
    }

    Row {
        anchors.left: parent.left
        height: parent.height
        Repeater {
            model: view.strips
            Rectangle {
                required property int index
                readonly property var crumb: view.crumbs[view.first - view.strips + index]
                readonly property bool isLocked: !!crumb && crumb.path === view.lockedAncestor
                width: view.stripWidth
                height: view.height
                color: hover.hovered ? Qt.alpha(theme.accent, 0.14)
                     : isLocked ? Qt.alpha(theme.accent, 0.08)
                     : Qt.alpha(theme.foreground, 0.035)
                Accessible.role: Accessible.Button
                Accessible.name: crumb ? (isLocked ? qsTr("Locked ancestor folder %1").arg(crumb.name) : qsTr("Ancestor folder %1").arg(crumb.name)) : ""
                Rectangle { anchors.right: parent.right; width: isLocked ? 2 : 1; height: parent.height; color: isLocked ? theme.accent : Qt.alpha(theme.foreground, 0.12) }
                Glyph {
                    visible: parent.isLocked
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    name: "lock"
                    size: 12
                    color: theme.accent
                }
                StashText {
                    anchors.centerIn: parent
                    color: hover.hovered || parent.isLocked ? theme.accent : theme.foreground
                    rotation: LayoutMirroring.enabled ? 90 : -90
                    width: Math.max(0, parent.height - 24)
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideMiddle
                    text: parent.crumb?.name ?? ""
                    size: 12
                }
                StashToolTip {
                    visible: hover.hovered && !!parent.crumb
                    text: parent.crumb ? (parent.isLocked ? qsTr("%1 (locked reference)").arg(parent.crumb.path) : parent.crumb.path) : ""
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (parent.crumb) view.focusFolder(parent.crumb.path, Qt.NoModifier, null) }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point) => {
                        if (parent.crumb)
                            stripMenu.showFor(parent.crumb.path, point.scenePosition)
                    }
                }
            }
        }
    }
    StashMenu {
        id: stripMenu
        property string targetPath: ""
        function showFor(path, at) {
            targetPath = path
            openAt(null, at)
        }
        StashMenuItem {
            text: stripMenu.targetPath === view.lockedAncestor ? qsTr("Unlock Reference Folder") : qsTr("Lock as Reference Folder")
            onTriggered: view.toggleLockAncestor(stripMenu.targetPath)
        }
        StashMenuItem {
            text: qsTr("Open Folder")
            onTriggered: if (stripMenu.targetPath) view.focusFolder(stripMenu.targetPath, Qt.NoModifier, null)
        }
    }
    // Read-only hover peek card (Phase 7.3.5), instantiated lazily only while
    // peeking and kept before `flick` so `flick` stays the last child item.
    Loader {
        active: view.peekPath.length > 0 && !!view.host && view.host.hoverPeek
        z: 30
        x: Math.max(8, Math.min(view.width - width - 8, view.LayoutMirroring.enabled ? 12 : (view.edges[view.countShown] || 280) + 8))
        y: Math.max(8, Math.min(view.height - height - 8, view.peekY))
        sourceComponent: Rectangle {
            id: peekCard
            objectName: "hoverPeekCard"
            width: Math.round(220 * theme.textScale)
            height: Math.min(Math.round(180 * theme.textScale), peekCol.implicitHeight + 16)
            radius: Math.min(6, theme.radius)
            color: theme.tooltipBackground
            border.width: 1
            border.color: theme.accent
            FolderModel {
                id: peekFolder
                path: view.peekPath
                showHidden: backend.folder.showHidden
                sortMode: "name"
            }
            Column {
                id: peekCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 4
                StashText {
                    width: parent.width
                    elide: Text.ElideMiddle
                    font.weight: Font.DemiBold
                    size: 12
                    color: theme.tooltipForeground
                    text: {
                        const parts = view.peekPath.split("/")
                        return parts[parts.length - 1] || view.peekPath
                    }
                }
                StashText {
                    width: parent.width
                    size: 11
                    color: theme.secondaryForeground
                    text: peekFolder.loading ? qsTr("Loading…")
                        : peekFolder.error ? peekFolder.error
                        : qsTr("%1 items").arg(peekFolder.count)
                }
                Repeater {
                    model: Math.min(5, peekFolder.count)
                    StashText {
                        required property int index
                        width: peekCol.width
                        elide: Text.ElideRight
                        size: 11
                        color: theme.tooltipForeground
                        text: peekFolder.get(index).name || ""
                    }
                }
            }
        }
    }
    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: view.strips * view.stripWidth
        clip: true
        acceptedButtons: Qt.NoButton
        // Every visible layout fills the viewport, including the last
        // column when the preview closes. Earlier lists remain scrollable.
        contentWidth: width + view.first * view.columnStep
        contentHeight: height
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 1800
        maximumFlickVelocity: 5000
        KineticScroll { duration: theme.reduceMotion ? 0 : theme.openDuration; target: flick; horizontal: true }
        onContentXChanged: {
            if (view.revealing || view.syncingTrail || backend.navigating)
                return
            view.lastPickedPath = ""
            const from = view.currentFrom()
            view.lastFrom = from
            view.loadColumns()
        }
        onContentWidthChanged: {
            // In RTL, growing or shrinking contentWidth shifts contentX = most - from;
            // keep the logical scroll offset steady instead of drifting.
            if (view.LayoutMirroring.enabled && !view.revealing && !view.syncingTrail && !backend.navigating)
                view.syncMirroredX(view.lastFrom)
        }
        onWidthChanged: view.revealEnd()
        ScrollBar.horizontal: StashScrollBar { }

        Item {
            id: row
            // Position synchronously so taps, drops and mirrored rows see
            // the same geometry even when navigation replaces a whole list.
            function at(start, span) { return LayoutMirroring.enabled ? width - start - span : start }
            readonly property int origin: view.first * view.columnStep
            width: flick.contentWidth
            height: flick.height

            // The folders on the way here, each showing which way the trail goes.
            Repeater {
                id: ancestors
                model: trail
                Item {
                    id: ancestor
                    x: row.at(slotIndex < 0 ? index * view.columnStep : row.origin + view.edges[slotIndex], width)
                    width: column.width + 1
                    required property int index
                    readonly property int slotIndex: index - view.first
                    required property string path
                    required property string next
                    property bool shown: false
                    readonly property var columnModel: folderLoader.item
                    height: row.height

                    FileListView {
                        id: column
                        anchors.left: parent.left
                        width: ancestor.slotIndex < 0 ? view.columnWidth
                            : view.edges[ancestor.slotIndex + 1] - view.edges[ancestor.slotIndex] - 1
                        height: parent.height
                        model: folderLoader.item
                        property bool revealed: false
                        Loader {
                            id: folderLoader
                            visible: false
                            active: ancestor.shown
                            onLoaded: column.revealNext()
                            sourceComponent: FolderModel {
                                path: ancestor.path
                                showHidden: backend.folder.showHidden
                                sortMode: { backend.sortsRevision; return backend.sortOf(ancestor.path) }
                                foldersFirst: backend.folder.foldersFirst
                                filter: backend.folder.filter
                                onLoaded: column.revealNext()
                            }
                        }
                        Connections {
                            target: view
                            function onRowHeightChanged() { Qt.callLater(column.revealNext) }
                        }
                        function revealNext() {
                            if (!model || model.count === 0 || height <= 0)
                                return
                            forceLayout()
                            positionViewAtIndex(Math.max(0, model.indexOf(ancestor.next)), ListView.Contain)
                            revealed = true
                        }
                        onHeightChanged: if (!revealed) revealNext()
                        ColumnDrop { items: column; folder: ancestor.path }
                        ColumnEmptyClick { items: column; folder: ancestor.path }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: (point) => {
                                const index = column.indexAt(point.position.x, point.position.y)
                                view.contextMenu(index >= 0 ? column.model.get(index) : null, ancestor.path, point.scenePosition)
                            }
                        }
                        Connections {
                            target: ancestor
                            function onNextChanged() { column.revealNext() }
                        }
                        delegate: FileRow {
                            width: column.width
                            zoom: view.zoom
                            chevron: true
                            trail: name === ancestor.next
                            onClicked: (modifiers) => view.pickItem(path, modifiers, tapScenePosition)
                            onActivated: backend.open(path)
                        }
                    }
                    Separator { boundary: ancestor.slotIndex + 1; anchors.right: parent.right }
                }
            }

            // The folder being shown: its selection is the window's.
            FileListView {
                id: here
                x: row.at(row.origin + view.edges[view.countShown - 1], width)
                function letGo() { view.letGo() }
                width: Math.max(0, flick.width - view.edges[view.countShown - 1] - (view.trailing ? view.detailsWidth + 1 : 0))
                height: row.height
                focus: true
                // Arrow keys go through Selecting so Ctrl/Alt/Meta combos aren't taken by ListView.
                keyNavigationEnabled: false
                // No cursor of its own to start with: the pane puts it back
                // where the last view had it, and one on the first item would
                // select that instead.
                currentIndex: -1
                highlightFollowsCurrentItem: false
                model: backend.folder
                onContentYChanged: if (!backend.navigating && !view.selectingPicked) view.lastPickedPath = ""

                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point) => view.contextMenu(selecting.menuAt(point), backend.path, point.scenePosition)
                }
                Band { view: here; rowHeight: view.rowHeight }
                ColumnDrop { items: here; folder: backend.path }

                Keys.onPressed: (event) => {
                    view.cancelPeek()
                    selecting.handleKey(event)
                }
                // Into a folder is the way the columns grow: leftward, when
                // mirrored.
                Keys.onRightPressed: (event) => {
                    if (!selecting.plain(event)) { event.accepted = false; return }
                    view.LayoutMirroring.enabled ? backend.goUp() : view.enter()
                }
                Keys.onLeftPressed: (event) => {
                    if (!selecting.plain(event)) { event.accepted = false; return }
                    view.LayoutMirroring.enabled ? view.enter() : backend.goUp()
                }

                delegate: FileRow {
                    id: hereRow
                    searchContext: true
                    width: here.width
                    zoom: view.zoom
                    chevron: true
                    current: selected
                    cursor: ListView.isCurrentItem && !selected
                    onClicked: (modifiers) => {
                        view.cancelPeek()
                        if (view.resumeDoubleClick(modifiers, tapScenePosition))
                            return
                        view.lastPickedPath = ""
                        view.pendingBand = null
                        selecting.click(index, modifiers)
                        here.forceActiveFocus()
                    }
                    onActivated: {
                        view.cancelPeek()
                        backend.open(path)
                    }
                    HoverHandler {
                        enabled: !!view.host && view.host.hoverPeek === true && hereRow.isDir
                        onHoveredChanged: {
                            if (hovered && InputMode.pointer && view.host && view.host.hoverPeek) {
                                peekTimer.pendingPath = hereRow.path
                                peekTimer.pendingY = hereRow.mapToItem(view, 0, 0).y
                                peekTimer.restart()
                            } else if (!hovered && (peekTimer.pendingPath === hereRow.path || view.peekPath === hereRow.path)) {
                                view.cancelPeek()
                            }
                        }
                    }
                }

                ColumnEmpty {
                    folder: backend.folder
                    readonly property bool searching: backend.folder.loading && backend.folder.query.length > 0
                    visible: here.count === 0 && (!backend.folder.loading || searching) && backend.folder.error.length === 0
                    text: searching ? qsTr("Searching…")
                        : backend.folder.query || backend.folder.narrow ? qsTr("No matches")
                        : plugins.views[backend.path] && plugins.views[backend.path].empty ? plugins.views[backend.path].empty : qsTr("Empty")
                }
            }
            Separator {
                boundary: view.countShown
                visible: view.trailing
                x: row.at(row.width - view.detailsWidth - 1, 1)
            }

            // A look inside the selected folder; clicking in it goes there.
            FileListView {
                id: inside
                opacity: previewMotion.amount
                scale: previewMotion.zoom
                width: view.detailsWidth
                height: row.height
                visible: view.showInside
                x: row.at(row.width - width, width)
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point) => {
                        const index = inside.indexAt(point.position.x, point.position.y)
                        view.contextMenu(index >= 0 ? inside.model.get(index) : null, view.selected.path, point.scenePosition)
                    }
                }
                model: FolderModel {
                    id: insideFolder
                    path: view.selected.isDir === true ? view.selected.path : ""
                    showHidden: backend.folder.showHidden
                    sortMode: { backend.sortsRevision; return backend.sortOf(insideFolder.path) }
                    foldersFirst: backend.folder.foldersFirst
                    filter: backend.folder.filter
                }
                Band {
                    view: inside
                    folder: insideFolder
                    rowHeight: view.rowHeight
                    onClickedEmpty: (modifiers, scenePos) => view.focusFolder(insideFolder.path, modifiers, scenePos)
                    onFinished: (paths) => view.pickItems(insideFolder.path, paths)
                }
                ColumnDrop { items: inside; folder: view.selected.path ?? "" }
                delegate: FileRow {
                    width: inside.width
                    zoom: view.zoom
                    chevron: true
                    current: selected
                    onClicked: (modifiers) => view.pickItem(path, modifiers, tapScenePosition)
                    onActivated: backend.open(path)
                }

                ColumnEmpty {
                    folder: inside.model
                    visible: inside.count === 0 && !inside.model.loading
                    text: inside.model.error.length > 0 ? inside.model.error : qsTr("Empty")
                }
            }

            // The selected file's details, where a folder would show what's
            // inside, filling the rest of the width. Loaded by URL so
            // PreviewPane isn't compiled until a file is selected, and
            // omitted when the viewport can't fit both the active column and
            // a readable preview.
            Loader {
                id: detailsColumn
                opacity: previewMotion.amount
                scale: previewMotion.zoom
                active: view.hasDetails && view.selected.path !== undefined && view.selected.isDir !== true
                visible: active
                x: row.at(row.width - width, width)
                width: view.detailsWidth
                height: row.height
                source: "PreviewPane.qml"
                onLoaded: item.folderPane = Qt.binding(() => view.detailsPane)
                // Unloading while `opensWith` has focus leaves activeFocus on
                // this FocusScope; hand it back to the active column.
                onActiveChanged: if (!active && view.activeFocus && !here.activeFocus) view.focusView()
            }
            Connections {
                target: detailsColumn.item
                function onFinished() { view.focusView() }
            }
        }
    }
}
