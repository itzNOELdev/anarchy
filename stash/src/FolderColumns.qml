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
        snapNextEdges = true
    }
    onWidthChanged: { promoted = ""; snapNextEdges = true }
    readonly property int first: Math.max(hidden, trail.count + 1 - capacity,
        promoted === backend.path ? Math.min(priorFirst, trail.count) : 0)
    readonly property int countShown: Math.max(1, trail.count + 1 - first)
    readonly property int collapsedCount: Math.max(0, first - hidden)
    readonly property int stripWidth: Math.round(28 * theme.textScale)
    readonly property int strips: collapsedCount > 0 && (width - slot - countShown * (minimum + 1)) >= stripWidth ? 1 : 0
    readonly property bool lockedInCollapsed: {
        if (!lockedAncestor || collapsedCount <= 0)
            return false
        for (let i = hidden; i < first && i < crumbs.length; ++i)
            if (crumbs[i].path === lockedAncestor)
                return true
        return false
    }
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
    property var ancestorWidths: ({})
    property int hereNeededWidth: minimum
    function measureHere() {
        hereNeededWidth = neededWidthForModel(backend.folder)
    }
    Connections {
        target: backend.folder
        function onLoaded() { view.measureHere() }
        function onCountChanged() { view.measureHere() }
    }
    Connections {
        target: theme
        function onFontChanged() { view.measureHere() }
    }
    onZoomChanged: { snapNextEdges = true; view.measureHere() }
    function neededWidthForModel(model, exactMax) {
        if (!model || model.count === 0)
            return minimum
        const limit = Math.min(model.count, 80)
        const widths = []
        let hasDir = false
        for (let r = 0; r < limit; ++r) {
            const entry = model.get(r)
            if (entry.isDir) hasDir = true
            widths.push(rowFontMetrics.advanceWidth(entry.name || ""))
        }
        widths.sort((a, b) => a - b)
        // Small folders or manual "Fit to Names" use the exact widest item.
        // Larger folders use the 90th percentile so one freak filename doesn't
        // skew the whole column layout.
        const idx = exactMax === true || widths.length <= 6
            ? widths.length - 1
            : Math.floor((widths.length - 1) * 0.9)
        const target = widths[idx]
        const chrome = 14 + Math.round(20 * zoom * theme.textScale) + 12 + (hasDir ? 24 : 0) + 14 + 8
        return Math.max(minimum, Math.ceil(target) + chrome)
    }
    // Allocate width among the n visible list columns:
    // - 50/50 (equal shares) when every column fits without truncation.
    // - When some truncate and others have spare room, shift dividers only as
    //   far from equal as needed to fit names without truncation (or, if total
    //   needed exceeds room, lend only spare width so short columns never
    //   truncate unnecessarily).
    // The trailing preview slot stays separate.
    function smartColumnWidths(avail, needed, minCol) {
        const n = needed.length
        if (n === 0) return []
        const eq = avail / n
        if (n === 1) return [avail]
        const clamped = needed.map(w => Math.max(minCol, w))
        if (clamped.every(w => w <= eq)) {
            const base = Math.floor(avail / n)
            let rem = avail - base * n
            return clamped.map(() => base + (rem-- > 0 ? 1 : 0))
        }
        const totalNeeded = clamped.reduce((a, b) => a + b, 0)
        let out
        if (totalNeeded <= avail) {
            // Every column fits! Start at needed widths and water-fill the
            // remaining slack upward so the layout stays as close to equal as
            // possible with zero truncation.
            out = clamped.slice()
            let slack = avail - totalNeeded
            while (slack > 0) {
                let minVal = Infinity
                let nextVal = Infinity
                const lows = []
                for (let k = 0; k < n; ++k) {
                    if (out[k] < minVal) {
                        nextVal = minVal
                        minVal = out[k]
                        lows.length = 0
                        lows.push(k)
                    } else if (out[k] === minVal) {
                        lows.push(k)
                    } else if (out[k] < nextVal) {
                        nextVal = out[k]
                    }
                }
                const step = nextVal === Infinity ? slack : Math.min(slack, (nextVal - minVal) * lows.length)
                const each = Math.floor(step / lows.length)
                if (each > 0) {
                    for (const k of lows) out[k] += each
                    slack -= each * lows.length
                } else {
                    for (let j = 0; j < slack; ++j) out[lows[j]] += 1
                    slack = 0
                }
            }
            return out
        }
        // Not enough room for every column to be fully untruncated. Keep each
        // column at least minCol, take surplus only from columns that fit with
        // room to spare, and give it to truncated columns proportionally.
        out = clamped.map(w => Math.min(w, eq))
        let pool = avail - out.reduce((a, b) => a + b, 0)
        let safety = 0
        while (pool > 0.01 && safety++ < n + 2) {
            let deficitSum = 0
            for (let k = 0; k < n; ++k)
                if (out[k] < clamped[k]) deficitSum += clamped[k] - out[k]
            if (deficitSum <= 0) break
            let given = 0
            for (let k = 0; k < n; ++k) {
                const need = clamped[k] - out[k]
                if (need <= 0) continue
                const add = Math.min(need, pool * (need / deficitSum))
                out[k] += add
                given += add
            }
            if (given <= 0.01) break
            pool -= given
        }
        const ints = out.map(v => Math.max(minCol, Math.floor(v)))
        let rem = avail - ints.reduce((a, b) => a + b, 0)
        // Distribute rounding remainder to columns with remaining deficit first.
        for (let k = 0; k < n && rem > 0; ++k) {
            if (ints[k] < clamped[k]) { ints[k]++; rem-- }
        }
        for (let k = 0; k < n && rem > 0; ++k) {
            ints[k]++; rem--
        }
        for (let k = n - 1; k >= 0 && rem < 0; --k) {
            if (ints[k] > minCol) { ints[k]--; rem++ }
        }
        return ints
    }
    // Boundary positions in logical pixels, relative to the first full column.
    readonly property var edges: {
        const room = Math.floor(flick.width)
        const total = countShown + (slot ? 1 : 0)
        if (room <= 0 || countShown <= 0) return [0, room]
        const hasSaved = ratios.length >= total - 1
        const keepPromoted = promoted === backend.path && priorEdges.length === total + 1
        if (hasSaved || keepPromoted) {
            const result = [0]
            for (let i = 1; i < total; ++i) {
                const max = room - (countShown - i) * (minimum + 1) - slot + (slot ? 0 : 1)
                const preferred = keepPromoted && i < countShown && priorEdges[i]
                    ? priorEdges[i] : Math.round(room * i / total)
                const wanted = ratios[i - 1] ? Math.round(ratios[i - 1] * room) : preferred
                result.push(Math.min(max, Math.max(result[i - 1] + minimum + 1, wanted)))
            }
            result.push(room)
            return result
        }
        // Keep the preview bar separate, sized like before.
        const previewW = slot
            ? Math.min(Math.max(slot, Math.round(room / (countShown + 1))),
                       Math.max(slot, room - countShown * (minimum + 1)))
            : 0
        const dividers = slot ? countShown : countShown - 1
        const avail = Math.max(countShown * minimum, room - previewW - dividers)
        const needed = []
        for (let k = 0; k < countShown - 1; ++k) {
            const idx = first + k
            const path = idx >= 0 && idx < trail.count ? trail.get(idx).path : ""
            const w = path && ancestorWidths[path] ? ancestorWidths[path] : minimum
            needed.push(w)
        }
        needed.push(Math.max(minimum, hereNeededWidth))
        const widths = smartColumnWidths(avail, needed, minimum)
        const result = [0]
        let pos = 0
        for (let k = 0; k < countShown - 1; ++k) {
            pos += widths[k] + 1
            result.push(pos)
        }
        if (slot)
            result.push(Math.max(result[result.length - 1] + minimum + 1, room - previewW))
        result.push(room)
        return result
    }
    function resizeEdge(i, value) {
        if (!host || !host.columnRatios || i <= 0 || i >= edges.length - 1) return
        snapNextEdges = true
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
        resizeEdge(i, edges[i - 1] + neededWidthForModel(model, true))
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
    // Smooth live column transitions: animate column boundaries and trailing
    // reveal in lockstep so new columns expand cleanly while neighbors squeeze
    // into place (no opacity flash, no sudden jump).
    readonly property int columnAnimDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property var animFromEdges: []
    property var animToEdges: []
    property real edgeProgress: 1
    property bool snapNextEdges: true
    // Maintained imperatively (not as a binding) so syncAnimatedEdges can
    // never create a QML binding loop with edges/animToEdges.
    property var displayEdges: []
    function updateDisplayEdges() {
        if (animToEdges.length === 0) {
            displayEdges = []
            return
        }
        if (edgeProgress >= 1 || animFromEdges.length !== animToEdges.length) {
            displayEdges = animToEdges.slice()
            return
        }
        const out = []
        for (let i = 0; i < animToEdges.length; ++i)
            out.push(Math.round(animFromEdges[i] + (animToEdges[i] - animFromEdges[i]) * edgeProgress))
        displayEdges = out
    }
    onEdgeProgressChanged: updateDisplayEdges()
    function displayEdgeAt(i) {
        const src = displayEdges
        if (i <= 0) return 0
        if (i < src.length) return src[i]
        return src.length > 0 ? src[src.length - 1] : Math.floor(flick.width)
    }
    function sameEdgeList(a, b) {
        if (a.length !== b.length) return false
        for (let i = 0; i < a.length; ++i)
            if (Math.abs(a[i] - b[i]) > 1) return false
        return true
    }
    function snapEdgesNow() {
        edgeAnim.stop()
        const target = edges.slice()
        animFromEdges = target
        animToEdges = target
        edgeProgress = 1
        snapNextEdges = false
        displayEdges = target
    }
    function syncAnimatedEdges() {
        const target = edges.slice()
        if (target.length < 2 || flick.width <= 0) {
            snapEdgesNow()
            return
        }
        let current
        if (animToEdges.length < 2) {
            current = target
        } else if (edgeProgress >= 1 || animFromEdges.length !== animToEdges.length) {
            current = animToEdges.slice()
        } else {
            current = []
            for (let i = 0; i < animToEdges.length; ++i)
                current.push(Math.round(animFromEdges[i] + (animToEdges[i] - animFromEdges[i]) * edgeProgress))
        }
        if (snapNextEdges || columnAnimDuration === 0 || sameEdgeList(current, target) || lastPath.length === 0) {
            snapEdgesNow()
            return
        }
        const room = target[target.length - 1]
        const len = Math.max(current.length, target.length)
        const from = []
        const to = []
        for (let i = 0; i < len; ++i) {
            from.push(i < current.length ? Math.min(current[i], room) : room)
            to.push(i < target.length ? target[i] : room)
        }
        animFromEdges = from
        animToEdges = to
        edgeProgress = 0
        displayEdges = from
        edgeAnim.restart()
    }
    NumberAnimation {
        id: edgeAnim
        target: view
        property: "edgeProgress"
        from: 0
        to: 1
        duration: view.columnAnimDuration
        easing.type: Easing.OutCubic
        onStopped: {
            if (view.edgeProgress >= 1) {
                const target = view.edges.slice()
                view.animFromEdges = target
                view.animToEdges = target
                view.displayEdges = target
            }
        }
    }
    property real trailingReveal: 1
    NumberAnimation {
        id: trailingRevealAnim
        target: view
        property: "trailingReveal"
        to: 1
        duration: view.columnAnimDuration
        easing.type: Easing.OutCubic
    }
    readonly property int visualDetailsWidth: slot && trailing
        ? Math.round(Math.max(0, flick.width - displayEdgeAt(countShown)) * trailingReveal)
        : 0
    onEdgesChanged: {
        syncAnimatedEdges()
        revealEnd(false, true)
    }
    onFirstChanged: revealEnd(lastPath.length > 0 && !LayoutMirroring.enabled)
    onTrailingChanged: {
        if (trailing && columnAnimDuration > 0 && lastPath.length > 0 && !snapNextEdges) {
            trailingReveal = 0
            trailingRevealAnim.restart()
        } else {
            trailingRevealAnim.stop()
            trailingReveal = 1
        }
    }
    onColumnStepChanged: { snapNextEdges = true; revealEnd() }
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
        const hadPath = lastPath.length > 0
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
                revealEnd(hadPath && !startedNow && !LayoutMirroring.enabled)
        }
    }
    onCrumbsChanged: syncTrail()
    Component.onCompleted: { syncTrail(); measureHere(); snapEdgesNow() }
    // Held steady while Backend::go() updates folder and breadcrumbs so
    // insideFolder and PreviewPane never flash on a transient row 0.
    property var selected: ({})
    // Value-compared key so background folder-count reloads on the same item
    // don't re-trigger reveal, and clearing selection leaves columns still.
    readonly property string selectedKey: (selected.path ?? "") + (selected.isDir === true ? "/" : "")
    onSelectedKeyChanged: {
        if (selected.path && !pendingReveal)
            revealEnd()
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
    // Slide columns visually via Translate while keeping flick.contentX
    // authoritative and synchronous for scrolling, hit-testing, and RTL math.
    property real revealSlide: 0
    NumberAnimation {
        id: revealSlideAnim
        target: view
        property: "revealSlide"
        to: 0
        duration: theme.reduceMotion ? 0 : theme.openDuration
        easing.type: Easing.OutCubic
    }
    function revealEnd(animate, deferLoad) {
        if (syncingTrail || revealing || backend.navigating || flick.width <= 0)
            return
        const oldX = flick.contentX
        revealing = true
        lastFrom = first * columnStep
        const target = view.LayoutMirroring.enabled ? 0 : lastFrom
        flick.contentX = target
        revealing = false
        const delta = target - oldX
        if (animate === true && !theme.reduceMotion && theme.openDuration > 0 && Math.abs(delta) > 1) {
            const clamped = Math.max(-flick.width, Math.min(flick.width, delta))
            revealSlide = clamped
            revealSlideAnim.restart()
        } else if (!animate) {
            revealSlideAnim.stop()
            revealSlide = 0
        }
        if (deferLoad === true)
            deferredLoadColumns.restart()
        else
            loadColumns()
    }
    Timer {
        id: deferredLoadColumns
        interval: 0
        onTriggered: view.loadColumns()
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
        position: view.displayEdgeAt(boundary)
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
    // Centered empty-state mark inside an empty column.
    component ColumnEmpty: EmptyNotice {
        anchors.fill: parent
        anchors.margins: 12
        color: theme.secondaryForeground
    }

    // Single compact ancestor-fold rail reclaiming horizontal column width:
    // the entire bar acts as the button, with one centered vertical fold line
    // broken cleanly around the « chevron and collapsed count.
    Rectangle {
        id: ancestorRail
        objectName: "ancestorRail"
        readonly property bool shown: view.strips > 0
        readonly property bool active: railHover.hovered || ancestorMenu.opened
        readonly property color lineColor: active || view.lockedInCollapsed
            ? Qt.alpha(theme.accent, active ? 0.30 : 0.22)
            : Qt.alpha(theme.foreground, 0.09)
        readonly property color fgColor: active || view.lockedInCollapsed
            ? theme.accent : theme.foreground
        property real reveal: shown ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: view.columnAnimDuration; easing.type: Easing.OutCubic } }
        visible: shown || reveal > 0.01
        enabled: shown
        opacity: reveal
        anchors.left: parent.left
        width: view.stripWidth
        height: view.height
        color: active ? Qt.alpha(theme.accent, 0.10) : Qt.alpha(theme.foreground, 0.02)
        Behavior on color { ColorAnimation { duration: theme.reduceMotion ? 0 : 120 } }
        Accessible.role: Accessible.Button
        Accessible.name: qsTr("%n collapsed ancestor folders", "", view.collapsedCount)

        onShownChanged: if (!shown && ancestorMenu.opened) ancestorMenu.close()

        // Leading accent edge on hover/open (mirrors automatically in RTL).
        Rectangle {
            anchors.left: parent.left
            width: 2
            height: parent.height
            color: theme.accent
            opacity: ancestorRail.active ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: theme.reduceMotion ? 0 : 120 } }
        }

        // Trailing column separator.
        Rectangle {
            anchors.right: parent.right
            width: view.lockedInCollapsed ? 2 : 1
            height: parent.height
            color: view.lockedInCollapsed ? theme.accent : ancestorRail.active ? Qt.alpha(theme.accent, 0.35) : Qt.alpha(theme.foreground, 0.12)
        }

        // Single centered vertical fold rule above the indicator, kept clear of
        // both the top edge and the chevron/count.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 16
            width: 1
            height: Math.max(0, railCenter.y - 12 - y)
            visible: height > 4
            color: ancestorRail.lineColor
            Behavior on color { ColorAnimation { duration: theme.reduceMotion ? 0 : 120 } }
        }

        Column {
            id: railCenter
            anchors.centerIn: parent
            spacing: 4
            Glyph {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "chevrons-left"
                size: 13
                rotation: view.LayoutMirroring.enabled ? 180 : 0
                opacity: ancestorRail.active || view.lockedInCollapsed ? 1 : 0.72
                color: ancestorRail.fgColor
            }
            StashText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(view.collapsedCount)
                size: 11
                font.weight: Font.DemiBold
                opacity: ancestorRail.active || view.lockedInCollapsed ? 1 : 0.82
                color: ancestorRail.active || view.lockedInCollapsed ? theme.accent : theme.secondaryForeground
            }
            Glyph {
                visible: view.lockedInCollapsed
                anchors.horizontalCenter: parent.horizontalCenter
                name: "lock"
                size: 9
                color: theme.accent
            }
        }

        // Matching vertical fold rule below the indicator, kept clear of both
        // the chevron/count and the bottom edge.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: railCenter.y + railCenter.height + 12
            width: 1
            height: Math.max(0, parent.height - 16 - y)
            visible: height > 4
            color: ancestorRail.lineColor
            Behavior on color { ColorAnimation { duration: theme.reduceMotion ? 0 : 120 } }
        }

        StashToolTip {
            visible: railHover.hovered && !ancestorMenu.opened && view.collapsedCount > 0
            x: view.LayoutMirroring.enabled ? -width - 8 : parent.width + 8
            y: Math.max(6, Math.min(parent.height - height - 6, Math.round(railHover.point.position.y - height / 2)))
            text: qsTr("%n collapsed folder(s) — click to jump", "", view.collapsedCount)
        }
        HoverHandler { id: railHover; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (point) => {
                if (ancestorMenu.opened) {
                    ancestorMenu.close()
                } else {
                    ancestorMenu.anchorY = point.position.y
                    ancestorMenu.open()
                }
            }
        }
    }

    Popup {
        id: ancestorMenu
        objectName: "ancestorMenu"
        parent: view
        property real anchorY: 6
        x: view.LayoutMirroring.enabled ? Math.max(6, view.width - view.stripWidth - width - 6) : view.stripWidth + 6
        y: Math.max(6, Math.min(view.height - height - 6, Math.round(anchorY - height / 2)))
        padding: 6
        width: Math.min(Math.max(188, Math.round(210 * theme.textScale)), Math.max(120, view.width - view.stripWidth - 16))
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent | Popup.CloseOnPressOutside
        background: Rectangle {
            radius: Math.min(8, theme.radius)
            color: theme.tooltipBackground
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.18)
        }
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: view.columnAnimDuration; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: view.columnAnimDuration; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1; to: 0; duration: theme.reduceMotion ? 0 : Math.min(140, view.columnAnimDuration); easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 1; to: 0.96; duration: theme.reduceMotion ? 0 : Math.min(140, view.columnAnimDuration); easing.type: Easing.OutCubic }
            }
        }
        contentItem: Column {
            spacing: 2
            Repeater {
                model: view.collapsedCount
                Rectangle {
                    id: ancestorRow
                    required property int index
                    readonly property var crumb: view.crumbs[view.hidden + index]
                    readonly property string crumbLabel: crumb ? (crumb.name === "~" ? qsTr("Home") : crumb.name) : ""
                    readonly property bool isLocked: !!crumb && crumb.path === view.lockedAncestor
                    width: parent.width
                    height: Math.round(30 * theme.textScale)
                    radius: Math.min(5, theme.radius)
                    color: rowHover.hovered ? Qt.alpha(theme.accent, 0.15)
                         : isLocked ? Qt.alpha(theme.accent, 0.08)
                         : "transparent"

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 6
                        spacing: 8
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            name: ancestorRow.crumb && ancestorRow.crumb.name === "~" ? "home" : "folder"
                            size: 13
                            color: rowHover.hovered || ancestorRow.isLocked ? theme.accent : theme.secondaryForeground
                        }
                        StashText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, parent.width - 42)
                            elide: Text.ElideMiddle
                            size: 12
                            color: rowHover.hovered || ancestorRow.isLocked ? theme.accent : theme.tooltipForeground
                            text: ancestorRow.crumbLabel
                        }
                        Item {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18
                            height: 18
                            visible: ancestorRow.isLocked || rowHover.hovered
                            Glyph {
                                anchors.centerIn: parent
                                name: "lock"
                                size: 11
                                color: ancestorRow.isLocked ? theme.accent : theme.secondaryForeground
                            }
                            TapHandler {
                                onTapped: {
                                    if (ancestorRow.crumb)
                                        view.toggleLockAncestor(ancestorRow.crumb.path)
                                }
                            }
                        }
                    }

                    HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: {
                            if (ancestorRow.crumb) {
                                ancestorMenu.close()
                                view.focusFolder(ancestorRow.crumb.path, Qt.NoModifier, null)
                            }
                        }
                    }
                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: (point) => {
                            if (ancestorRow.crumb)
                                stripMenu.showFor(ancestorRow.crumb.path, point.scenePosition)
                        }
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
        id: peekLoader
        readonly property bool peekOpen: view.peekPath.length > 0 && !!view.host && view.host.hoverPeek
        property real reveal: peekOpen ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: view.columnAnimDuration; easing.type: Easing.OutCubic } }
        active: peekOpen || reveal > 0.01
        visible: active
        opacity: reveal
        scale: 0.96 + 0.04 * reveal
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
        onMovementStarted: { revealSlideAnim.stop(); view.revealSlide = 0 }
        onContentXChanged: {
            if (view.revealing || view.syncingTrail || backend.navigating)
                return
            revealSlideAnim.stop()
            view.revealSlide = 0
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
        onWidthChanged: { view.snapNextEdges = true; view.revealEnd() }
        ScrollBar.horizontal: StashScrollBar { }

        Item {
            id: row
            // Position synchronously so taps, drops and mirrored rows see
            // the same geometry even when navigation replaces a whole list.
            function at(start, span) { return LayoutMirroring.enabled ? width - start - span : start }
            readonly property int origin: view.first * view.columnStep
            width: flick.contentWidth
            height: flick.height
            transform: Translate { x: view.revealSlide }

            // The folders on the way here, each showing which way the trail goes.
            Repeater {
                id: ancestors
                model: trail
                Item {
                    id: ancestor
                    x: row.at(slotIndex < 0 ? index * view.columnStep : row.origin + view.displayEdgeAt(slotIndex), width)
                    width: column.width + 1
                    required property int index
                    readonly property int slotIndex: index - view.first
                    required property string path
                    required property string next
                    property bool shown: false
                    readonly property var columnModel: folderLoader.item
                    function measure() {
                        const w = view.neededWidthForModel(folderLoader.item)
                        if (view.ancestorWidths[ancestor.path] === w) return
                        const updated = Object.assign({}, view.ancestorWidths)
                        updated[ancestor.path] = w
                        view.ancestorWidths = updated
                    }
                    Connections {
                        target: view
                        function onZoomChanged() { ancestor.measure() }
                    }
                    Connections {
                        target: theme
                        function onFontChanged() { ancestor.measure() }
                    }
                    height: row.height

                    FileListView {
                        id: column
                        anchors.left: parent.left
                        y: 4
                        width: ancestor.slotIndex < 0 ? view.columnWidth
                            : Math.max(0, view.displayEdgeAt(ancestor.slotIndex + 1) - view.displayEdgeAt(ancestor.slotIndex) - 1)
                        height: Math.max(0, parent.height - 4)
                        model: folderLoader.item
                        property bool revealed: false
                        Loader {
                            id: folderLoader
                            visible: false
                            active: ancestor.shown
                            onLoaded: { column.revealNext(); ancestor.measure() }
                            sourceComponent: FolderModel {
                                path: ancestor.path
                                showHidden: backend.folder.showHidden
                                sortMode: { backend.sortsRevision; return backend.sortOf(ancestor.path) }
                                foldersFirst: backend.folder.foldersFirst
                                filter: backend.folder.filter
                                onLoaded: { column.revealNext(); ancestor.measure() }
                                onCountChanged: ancestor.measure()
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
                    // Static hairline for scrolled-off ancestors; visible dividers
                    // sit above all columns inside `row` so their full hit zone
                    // and SplitHCursor work on both sides.
                    Rectangle {
                        visible: ancestor.slotIndex < 0
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: Qt.alpha(theme.foreground, 0.12)
                    }
                }
            }

            // The folder being shown: its selection is the window's.
            FileListView {
                id: here
                x: row.at(row.origin + view.displayEdgeAt(view.countShown - 1), width)
                y: 4
                function letGo() { view.letGo() }
                width: Math.max(0, flick.width - view.displayEdgeAt(view.countShown - 1) - (view.trailing && view.visualDetailsWidth > 0 ? view.visualDetailsWidth + 1 : 0))
                height: Math.max(0, row.height - 4)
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
                    view.promoted = ""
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
                        view.promoted = ""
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
                    readonly property bool pluginEmpty: !!(plugins.views[backend.path] && plugins.views[backend.path].empty)
                    visible: here.count === 0 && (!backend.folder.loading || searching) && backend.folder.error.length === 0
                    glyph: searching || backend.folder.query || backend.folder.narrow ? "search" : "folder"
                    showLabel: searching || !!(backend.folder.query || backend.folder.narrow) || pluginEmpty
                    text: searching ? qsTr("Searching…")
                        : backend.folder.query || backend.folder.narrow ? qsTr("No matches")
                        : pluginEmpty ? plugins.views[backend.path].empty : qsTr("Empty")
                }
            }
            // Interactive column dividers stacked above every column sibling so
            // both halves of the grab zone and the SplitHCursor win cleanly.
            Repeater {
                model: Math.max(0, view.countShown - 1)
                Separator {
                    required property int index
                    boundary: index + 1
                    z: 10
                    x: row.at(row.origin + view.displayEdgeAt(boundary) - 1, 1)
                }
            }
            Separator {
                boundary: view.countShown
                z: 10
                visible: view.trailing
                x: row.at(row.width - view.visualDetailsWidth - 1, 1)
            }

            // A look inside the selected folder; clicking in it goes there.
            FileListView {
                id: inside
                width: view.detailsWidth
                y: 4
                height: Math.max(0, row.height - 4)
                property real reveal: view.showInside ? 1 : 0
                Behavior on reveal { NumberAnimation { duration: view.columnAnimDuration; easing.type: Easing.OutCubic } }
                visible: view.showInside || reveal > 0.01
                enabled: view.showInside
                opacity: reveal
                scale: 0.985 + 0.015 * reveal
                x: row.at(row.width - view.visualDetailsWidth, width)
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
                    glyph: inside.model.error.length > 0 ? "warning" : "folder"
                    showLabel: inside.model.error.length > 0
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
                readonly property bool detailsOpen: view.hasDetails && view.selected.path !== undefined && view.selected.isDir !== true
                property real reveal: detailsOpen ? 1 : 0
                Behavior on reveal { NumberAnimation { duration: view.columnAnimDuration; easing.type: Easing.OutCubic } }
                active: detailsOpen || reveal > 0.01
                visible: active
                enabled: detailsOpen
                opacity: reveal
                scale: 0.985 + 0.015 * reveal
                x: row.at(row.width - view.visualDetailsWidth, width)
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
