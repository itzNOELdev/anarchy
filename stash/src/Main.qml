import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtCore

// The window: one bar across the top, under it the sidebar, one folder pane
// or two side by side (Ctrl+Alt+N splits, Ctrl+W closes the right one).
// Each pane's path sits in the bar above its files; the sidebar follows
// the pane used last.
ApplicationWindow {
    id: win
    // A file chooser's window is a dialog, the size of GTK's.
    width: chooser ? 875 : 1280
    height: chooser ? 600 : 800
    minimumWidth: 720
    minimumHeight: 460
    visible: true
    title: {
        if (chooser && chooser.title.length > 0)
            return chooser.title
        return activePane && activePane.paneBackend.title.length > 0 ? activePane.paneBackend.title : qsTr("Files")
    }
    color: theme.background

    // Rows and tiles start their drags through this.
    readonly property alias drags: drags
    FileDrag { id: drags }

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.foreground: theme.foreground
    Material.background: theme.background
    Material.roundedScale: theme.radius

    // A right-to-left layout direction mirrors the window, its menus and
    // tooltips included: they live in the window's overlay, outside its other
    // items.
    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true

    // Hyprland sizes a new window only once it's on screen: the first frames
    // are drawn at the size asked for above (or the compositor's first
    // guess), then the real size arrives and everything moves. The contents
    // stay hidden until that size is in, or until it's clear none is coming,
    // so they first appear where they'll stay. Until then they take no
    // clicks or keys either, so nothing acts on files no one can see yet.
    property bool settled: false
    onSettledChanged: if (activePane) activePane.focusView()
    property bool drawn: false
    onFrameSwapped: if (!drawn) { drawn = true; settleTimer.start() }
    onWidthChanged: if (drawn) settled = true
    onHeightChanged: if (drawn) settled = true
    Timer { id: settleTimer; interval: 150; onTriggered: win.settled = true }

    property bool helpVisible: false
    // The shortcuts take the keyboard while they're shown, and give it back
    // to the files.
    onHelpVisibleChanged: {
        if (helpVisible) {
            if (help.item)
                help.item.forceActiveFocus()
        } else if (activePane) {
            activePane.focusView()
        }
    }
    // Columns on a first launch; after that, whichever view was used last.
    property string viewMode: "columns"
    property real zoom: 1

    // The active FolderPane of the left pane group (attached by Windows).
    property var leftPane: null
    // The active FolderPane of the right pane group while the window is split.
    property var rightPane: null
    // The pane keys, the sidebar and the details go to.
    property var activePane: null
    readonly property bool split: rightPane !== null
    // Exposed separately from `typing` so FolderPane can read chooser state
    // without a circular binding back through `activePane.typing`.
    readonly property bool chooserTyping: !!chooserBar.item && chooserBar.item.typing
    readonly property bool chooserAsking: !!chooserBar.item && chooserBar.item.asking
    // Whether keys are going into a text field. The right pane can go before
    // the window does when it closes, leaving activePane null.
    readonly property bool typing: (!!activePane && activePane.typing) || chooserTyping

    // The process works in the folder the window used last shows, in the
    // pane used last, for Reynard's terminal key to open there.
    onActiveChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()
    onActivePaneChanged: if (active && activePane) activePane.paneBackend.keepWorkingDirectory()

    // Remembers the view between launches (~/.config/stash/stash.conf).
    property real sidebarSize: 190
    property bool compactSidebar: false
    property string density: "standard"
    property bool distractionFree: false
    property bool showPathBar: true
    property bool showStatusBar: true
    property bool showSizeCol: true
    property bool showDateCol: true
    property string listColOrder: "size-date"
    property string thumbBg: "transparent"
    property bool hoverPeek: false
    property string startupMode: "home"
    property string startupFolder: ""
    property string splitOrientation: "horizontal"
    property real splitRatioHorizontal: 0.5
    property real splitRatioVertical: 0.5
    property string defaultConflictPolicy: "ask" // "ask", "skip", "keepBoth", "replace"
    property string queuePolicy: "sequential" // "sequential", "parallel-read"
    property bool preserveTimesPerms: true
    property bool verifyCopyDefault: false
    property int quickLookCacheMb: 128
    property var columnRatios: ({})
    onColumnRatiosChanged: preferences.widths = JSON.stringify(columnRatios)
    Settings {
        id: preferences
        property alias sidebarSize: win.sidebarSize
        property alias compactSidebar: win.compactSidebar
        property alias density: win.density
        property alias showPathBar: win.showPathBar
        property alias showStatusBar: win.showStatusBar
        property alias showSizeCol: win.showSizeCol
        property alias showDateCol: win.showDateCol
        property alias listColOrder: win.listColOrder
        property alias thumbBg: win.thumbBg
        property alias hoverPeek: win.hoverPeek
        property alias defaultConflictPolicy: win.defaultConflictPolicy
        property alias queuePolicy: win.queuePolicy
        property alias preserveTimesPerms: win.preserveTimesPerms
        property alias verifyCopyDefault: win.verifyCopyDefault
        property alias quickLookCacheMb: win.quickLookCacheMb
        property alias startupMode: win.startupMode
        property alias startupFolder: win.startupFolder
        property alias splitOrientation: win.splitOrientation
        property alias splitRatioHorizontal: win.splitRatioHorizontal
        property alias splitRatioVertical: win.splitRatioVertical
        property string widths: ""
        Component.onCompleted: {
            try { win.columnRatios = JSON.parse(widths || "{}") || {} }
            catch (error) { win.columnRatios = {} }
        }
        property alias viewMode: win.viewMode
        property alias zoom: win.zoom
    }

    function attachLeftPane(pane) {
        if (leftPane === pane)
            return
        const prev = leftPane
        leftPane = pane
        leftTabStrip.tabModel = windows.tabsFor(win, false)
        if (!pane)
            return
        pane.parent = leftHost
        pane.anchors.fill = leftHost
        pane.barLeft = Qt.binding(() => sidebar.width + 1)
        pane.tabStripHeight = Qt.binding(() => leftTabStrip.height)
        pane.closable = false
        if (!activePane || activePane === prev)
            activePane = pane
    }
    function attachRightPane(pane) {
        if (rightPane === pane)
            return
        const prev = rightPane
        if (prev && prev.closeRequested)
            prev.closeRequested.disconnect(closeSplit)
        rightPane = pane
        rightTabStrip.tabModel = pane ? windows.tabsFor(win, true) : null
        if (!pane)
            return
        pane.parent = splitHost
        pane.anchors.fill = splitHost
        pane.barLeft = Qt.binding(() => (win.splitOrientation === "vertical" || win.compactSplit) ? sidebar.width + 1 : 0)
        pane.tabStripHeight = Qt.binding(() => rightTabStrip.height)
        pane.closable = true
        pane.closeRequested.connect(closeSplit)
        if (activePane === prev)
            activePane = pane
    }
    readonly property int minSplitPaneSize: Math.round(300 * theme.textScale)
    readonly property bool compactSplit: split && (
        splitOrientation === "horizontal"
            ? splitArea.width < minSplitPaneSize * 2 + 1
            : splitArea.height < Math.round(180 * theme.textScale) * 2 + 1
    )
    readonly property real activeSplitRatio: splitOrientation === "horizontal" ? splitRatioHorizontal : splitRatioVertical
    function setSplitRatio(r) {
        const clamped = Math.max(0.2, Math.min(0.8, r))
        if (splitOrientation === "horizontal")
            splitRatioHorizontal = clamped
        else
            splitRatioVertical = clamped
    }
    function resetSplitRatio() { setSplitRatio(0.5) }
    function toggleSplitOrientation() { splitOrientation = splitOrientation === "horizontal" ? "vertical" : "horizontal" }
    function swapPanes() { if (split) windows.swapPanes(win) }
    function openCompare() {
        if (!split || !leftPane || !rightPane)
            return
        compareLoader.active = true
        compareLoader.item.openFor(leftPane.paneBackend.path, rightPane.paneBackend.path)
    }

    readonly property bool activeIsRight: split && activePane === rightPane
    readonly property bool anyModalOpen: (!!activePane && activePane.modalOpen) || (!!rightPane && rightPane.modalOpen) || helpVisible || chooserAsking || windowConfirm.up
                                         || (!!paletteLoader.item && paletteLoader.item.up) || (!!prefsLoader.item && prefsLoader.item.up)
                                         || (!!tagDialogLoader.item && tagDialogLoader.item.up) || (!!smartFolderDialogLoader.item && smartFolderDialogLoader.item.up)
                                         || (!!opsPanelLoader.item && opsPanelLoader.item.up) || (!!duplicatesLoader.item && duplicatesLoader.item.up)
                                         || (!!propertiesLoader.item && propertiesLoader.item.up) || (!!storageLoader.item && storageLoader.item.up)
                                         || (!!burnLoader.item && burnLoader.item.up) || (!!gitDialogLoader.item && gitDialogLoader.item.up)
                                         || (!!pluginManagerLoader.item && pluginManagerLoader.item.up)

    function openOperations() {
        if (chooser) return
        opsPanelLoader.active = true
        opsPanelLoader.item.openOps()
    }
    function openDuplicates(folder) {
        if (chooser) return
        duplicatesLoader.active = true
        duplicatesLoader.item.openFor(folder || (activePane ? activePane.paneBackend.path : places.home))
    }
    function openProperties(paths) {
        if (chooser) return
        propertiesLoader.active = true
        const list = paths && paths.length > 0 ? paths : (activePane ? activePane.selectedPaths() : [])
        if (list.length > 0)
            propertiesLoader.item.openFor(list)
    }
    function openStorage(startPath, initialTab) {
        if (chooser) return
        storageLoader.active = true
        storageLoader.item.openDialog(startPath || (activePane ? activePane.paneBackend.path : places.home), initialTab || 0)
    }
    function openBurn(imagePath, target) {
        if (chooser) return
        burnLoader.active = true
        burnLoader.item.openFor(imagePath, target)
    }
    function openGit(folderPath, targetPath) {
        if (chooser) return
        gitDialogLoader.active = true
        gitDialogLoader.item.openFor(folderPath || (activePane ? activePane.paneBackend.path : places.home), targetPath || "")
    }
    function openPluginManager() {
        if (chooser) return
        pluginManagerLoader.active = true
        pluginManagerLoader.item.openDialog()
    }
    function toggleTerminalDrawer() {
        if (chooser || typeof terminalSession === "undefined" || !terminalSession) return
        if (!terminalSession.enabled)
            terminalSession.enabled = true
        terminalSession.open = !terminalSession.open
        if (terminalSession.open && activePane) {
            const t = windows.tabsFor(win, win.activeIsRight)
            if (t)
                terminalSession.activateForPage(t.activePageId, activePane.paneBackend.path)
        }
    }

    function openCommandPalette() {
        if (chooser) return
        if (paletteLoader.item && paletteLoader.item.up) {
            paletteLoader.item.dismiss()
            return
        }
        paletteLoader.active = true
        paletteLoader.item.openPalette()
    }
    function openPreferences(initialCategory) {
        if (chooser) return
        prefsLoader.active = true
        prefsLoader.item.openPrefs(initialCategory || "general")
    }
    function openTagDialog() {
        if (chooser) return
        tagDialogLoader.active = true
        tagDialogLoader.item.openTags()
    }
    function openSmartFolderDialog(item) {
        if (chooser) return
        smartFolderDialogLoader.active = true
        if (item)
            smartFolderDialogLoader.item.openEdit(item)
        else
            smartFolderDialogLoader.item.openNew(activePane ? activePane.paneBackend.path : places.home,
                                                 activePane ? activePane.paneBackend.folder.query : "")
    }
    function actionContext() {
        const p = activePane
        const b = p ? p.paneBackend : null
        const ops = p ? p.paneFileOps : null
        const path = b ? b.path : ""
        const cur = p ? p.current : ({})
        const isLocal = path.startsWith("/")
        return {
            choosing: !!chooser,
            split: win.split,
            inTrash: p ? p.inTrash : false,
            inView: p ? p.inView : false,
            isLocal: isLocal,
            hasCurrent: !!cur && !!cur.path,
            currentIsDir: !!cur && cur.isDir === true,
            hasSelection: !!b && b.folder.selectedCount > 0,
            hasMultiSelection: !!b && b.folder.selectedCount > 1,
            canPaste: !!ops && ops.canPaste,
            hasOtherDest: win.split && windows.otherPanePath(win, win.activeIsRight).length > 0,
            closedTabCount: windows.closedTabCount(win),
            tabCount: windows.pageCount(win, win.activeIsRight),
            canBack: !!b && b.canBack,
            canForward: !!b && b.canForward,
            shelfCount: typeof shelf !== "undefined" && shelf ? shelf.count : 0,
            shelfUnpinnedCount: typeof shelf !== "undefined" && shelf ? (shelf.count - shelf.pinnedCount) : 0
        }
    }
    function executeAction(id) {
        const p = activePane
        const b = p ? p.paneBackend : null
        const ops = p ? p.paneFileOps : null
        const paths = p ? p.selectedPaths() : []
        const cur = p ? p.current : ({})
        const otherDest = win.split ? windows.otherPanePath(win, win.activeIsRight) : ""
        switch (id) {
        case "file.open": if (b && cur.path) b.open(cur.path); break
        case "file.preview": if (b) b.togglePreview(cur.path || ""); break
        case "file.rename": if (p) p.renameSelection(cur, true); break
        case "file.duplicate": if (ops && cur.path) ops.duplicate(cur.path); break
        case "file.copy": if (ops && paths.length > 0) ops.copy(paths); break
        case "file.cut": if (ops && paths.length > 0) ops.cut(paths); break
        case "file.paste": if (ops && b) ops.paste(b.path); break
        case "file.pasteSymlinks": if (ops && b) ops.pasteSymlinks(b.path); break
        case "file.copyNames": if (ops && paths.length > 0) ops.copyNames(paths); break
        case "file.copyPaths": if (ops && b) ops.yank(paths.length > 0 ? paths : [b.path]); break
        case "file.copyRelativePaths": if (ops && b && paths.length > 0) ops.copyRelativePaths(paths, b.path); break
        case "file.copyFileUrls": if (ops && paths.length > 0) ops.copyFileUrls(paths); break
        case "file.newFolder": if (p && b) p.openNewFolder(b.path); break
        case "file.addToShelf": if (typeof shelf !== "undefined" && shelf && paths.length > 0) shelf.add(paths); break
        case "file.compress": if (ops && paths.length > 0) ops.compress(paths); break
        case "file.extract": if (ops && paths.length > 0) ops.extract(paths); break
        case "file.pinFolder": if (p && b) p.togglePin(cur.isDir ? cur.path : b.path); break
        case "file.trash": if (p) p.deleteSelected(); break
        case "file.deleteForever": if (p) p.confirmDelete(paths); break
        case "file.openOtherPane": if (b) windows.openInOtherPane(win, win.activeIsRight, cur.isDir ? cur.path : b.path); break
        case "file.copyOtherPane": if (ops && otherDest && paths.length > 0) ops.copyTo(paths, otherDest); break
        case "file.moveOtherPane": if (ops && otherDest && paths.length > 0) ops.moveTo(paths, otherDest); break
        case "file.undo": if (ops) ops.undo(); break
        case "file.redo": if (ops) ops.redo(); break
        case "file.selectAll": if (b) b.folder.selectAll(); break
        case "file.invertSelection": if (b) b.folder.invertSelection(); break
        case "nav.back": if (b) b.back(); break
        case "nav.forward": if (b) b.forward(); break
        case "nav.up": if (b) b.goUp(); break
        case "nav.home": if (b) b.navigate(places.home); break
        case "nav.editPath": if (p) p.editPath(); break
        case "nav.search": if (p) p.openSearch(); break
        case "nav.reload": if (b) { b.folder.reload(); places.refresh(); plugins.refresh() } break
        case "view.columns": if (p) p.viewMode = "columns"; break
        case "view.list": if (p) p.viewMode = "list"; break
        case "view.grid": if (p) p.viewMode = "grid"; break
        case "view.toggleHidden": if (b) b.folder.showHidden = !b.folder.showHidden; break
        case "view.zoomIn": if (p) p.zoomBy(1); break
        case "view.zoomOut": if (p) p.zoomBy(-1); break
        case "view.zoomReset": if (p) p.zoom = 1; break
        case "view.sortNext": if (p) p.stepSort(1); break
        case "view.sortPrev": if (p) p.stepSort(-1); break
        case "view.toggleFoldersFirst": if (p) p.toggleFoldersFirst(); break
        case "tab.new": windows.newTab(win, win.activeIsRight, "", true); break
        case "tab.reopen": windows.reopenTab(win, win.activeIsRight); break
        case "tab.close": windows.handleCloseShortcut(win, win.activeIsRight); break
        case "tab.next": windows.cycleTab(win, win.activeIsRight, 1); break
        case "tab.prev": windows.cycleTab(win, win.activeIsRight, -1); break
        case "tab.duplicate": windows.duplicateTab(win, win.activeIsRight, 0); break
        case "tab.togglePin": windows.togglePinTab(win, win.activeIsRight, 0); break
        case "split.toggle": win.openSplit(); break
        case "split.swap": win.swapPanes(); break
        case "split.stack": win.toggleSplitOrientation(); break
        case "split.link": windows.toggleLinkedNav(win); break
        case "split.compare": win.openCompare(); break
        case "shelf.toggle": if (typeof shelf !== "undefined" && shelf) shelf.open = !shelf.open; break
        case "shelf.clearUnpinned": if (typeof shelf !== "undefined" && shelf) shelf.clearUnpinned(); break
        case "network.connect": if (p) p.openNetwork(); break
        case "nearby.localsend": if (p) p.openNearby(); break
        case "window.new": if (b) b.newWindow(); break
        case "window.commandPalette": win.openCommandPalette(); break
        case "window.operations": win.openOperations(); break
        case "file.findDuplicates": win.openDuplicates(b ? b.path : places.home); break
        case "file.properties": win.openProperties(paths.length > 0 ? paths : (b ? [b.path] : [])); break
        case "storage.manager": win.openStorage(b ? b.path : places.home, 0); break
        case "storage.usage": win.openStorage(b ? b.path : places.home, 1); break
        case "dev.git": win.openGit(b ? b.path : places.home, cur.path || ""); break
        case "dev.terminal": win.toggleTerminalDrawer(); break
        case "plugins.manager": win.openPluginManager(); break
        case "window.preferences": win.openPreferences("general"); break
        case "window.help": win.helpVisible = !win.helpVisible; break
        }
    }
    property bool closingConfirmed: false
    property bool waitingForCancel: false

    Timer {
        id: cancelWaitTimer
        interval: 60
        repeat: true
        running: win.waitingForCancel
        onTriggered: {
            if (!windows.hasActiveTransfer(win)) {
                win.waitingForCancel = false
                win.closingConfirmed = true
                win.close()
            }
        }
    }

    onClosing: (close) => {
        if (chooser || closingConfirmed)
            return
        if (windows.hasActiveTransfer(win)) {
            close.accepted = false
            windowConfirm.ask(
                qsTr("Transfers are still running"),
                qsTr("Closing this window would interrupt active or waiting file operations. Keep it open or cancel them safely."),
                qsTr("Cancel Transfer"),
                () => {
                    windows.cancelWindowTransfers(win)
                    if (!windows.hasActiveTransfer(win)) {
                        win.closingConfirmed = true
                        win.close()
                    } else {
                        win.waitingForCancel = true
                    }
                },
                true
            )
            windowConfirm.preferCancel()
        } else if (typeof terminalSession !== "undefined" && terminalSession && terminalSession.foregroundBusy) {
            close.accepted = false
            windowConfirm.ask(
                qsTr("A terminal command is still running"),
                qsTr("Closing this window will end the active foreground process in the terminal drawer."),
                qsTr("Close Anyway"),
                () => {
                    terminalSession.stopForPage(terminalSession.activePageId)
                    win.closingConfirmed = true
                    win.close()
                },
                true
            )
            windowConfirm.preferCancel()
        }
    }

    Connections {
        target: windows
        function onPinnedCloseRequested(targetWin, right, pageId, title) {
            if (targetWin !== win)
                return
            windowConfirm.ask(
                qsTr("Unpin and close “%1”?").arg(title),
                qsTr("This tab is pinned. Unpin it to close it, or cancel to keep it open."),
                qsTr("Unpin"),
                () => windows.unpinAndCloseTab(win, right, pageId),
                false
            )
            windowConfirm.preferCancel()
        }
    }

    // Ctrl+Alt+N: a second pane on the right, starting where the active
    // one is. Pressed again, it moves the keyboard there.
    function openSplit() {
        if (!rightPane) {
            const pane = windows.openSplit(win, activePane ? activePane.paneBackend.path : "")
            if (!pane)
                return
            attachRightPane(pane)
        }
        rightPane.focusView()
    }
    function closeSplit() {
        if (!rightPane)
            return
        activePane = leftPane
        rightPane = null
        rightTabStrip.tabModel = null
        windows.closeSplit(win)
        if (leftPane)
            leftPane.focusView()
    }

    function actionBound(id, seq) {
        if (typeof actionRegistry === "undefined" || !actionRegistry)
            return true
        void actionRegistry.keymapRevision
        return actionRegistry.shortcutsFor(id).indexOf(seq) >= 0
    }
    // Live dynamic shortcuts for custom bindings and non-default profiles (Phase 9.4).
    Instantiator {
        model: {
            if (typeof actionRegistry === "undefined" || !actionRegistry || chooser)
                return []
            void actionRegistry.keymapRevision
            const skip = new Set(["tab.new", "tab.reopen", "tab.close", "tab.next", "tab.prev",
                                  "split.toggle", "window.commandPalette", "window.preferences", "window.help"])
            return actionRegistry.activeBindings().filter(b => b.isCustom && !skip.has(b.id))
        }
        delegate: Shortcut {
            required property var modelData
            sequence: modelData.sequence
            enabled: !chooser && (
                (modelData.id === "window.commandPalette" && !!paletteLoader.item && paletteLoader.item.up)
                || (!win.typing && !win.anyModalOpen
                    && (modelData.sequence.length > 1 || (typeof actionRegistry !== "undefined" && !!actionRegistry && actionRegistry.profile === "vim")))
            )
            onActivated: win.executeAction(modelData.id)
        }
    }
    Shortcut { sequence: "?"; enabled: (!win.typing || win.helpVisible) && win.actionBound("window.help", "?"); onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Ctrl+Shift+P"; enabled: !chooser && (!win.anyModalOpen || (!!paletteLoader.item && paletteLoader.item.up)) && win.actionBound("window.commandPalette", "Ctrl+Shift+P"); onActivated: win.openCommandPalette() }
    Shortcut { sequence: "Ctrl+Shift+O"; enabled: !chooser && !win.anyModalOpen && win.actionBound("window.operations", "Ctrl+Shift+O"); onActivated: win.openOperations() }
    Shortcut { sequence: "Ctrl+Shift+F"; enabled: !chooser && !win.anyModalOpen; onActivated: win.distractionFree = !win.distractionFree }
    Shortcut { sequence: "Ctrl+,"; enabled: !chooser && !win.anyModalOpen && win.actionBound("window.preferences", "Ctrl+,"); onActivated: win.openPreferences("general") }
    Shortcut { sequence: "Escape"; enabled: win.helpVisible; onActivated: win.helpVisible = false }
    Shortcut { sequence: "Escape"; enabled: !chooser && typeof shelf !== "undefined" && !!shelf && shelf.open && !win.anyModalOpen; onActivated: shelfDrawer.closeDrawer() }
    Shortcut { sequence: "Ctrl+Alt+N"; enabled: !win.typing && win.actionBound("split.toggle", "Ctrl+Alt+N"); onActivated: win.openSplit() }
    Shortcut { sequence: "Ctrl+T"; enabled: !chooser && !win.anyModalOpen && win.actionBound("tab.new", "Ctrl+T"); onActivated: windows.newTab(win, win.activeIsRight, "", true) }
    Shortcut { sequence: "Ctrl+Shift+T"; enabled: !chooser && !win.anyModalOpen && windows.closedTabCount(win) > 0 && win.actionBound("tab.reopen", "Ctrl+Shift+T"); onActivated: windows.reopenTab(win, win.activeIsRight) }
    Shortcut { sequence: "Ctrl+Tab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1 && win.actionBound("tab.next", "Ctrl+Tab"); onActivated: windows.cycleTab(win, win.activeIsRight, 1) }
    Shortcut { sequence: "Ctrl+Shift+Tab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1 && win.actionBound("tab.prev", "Ctrl+Shift+Tab"); onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+Backtab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+PgDown"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1 && win.actionBound("tab.next", "Ctrl+PgDown"); onActivated: windows.cycleTab(win, win.activeIsRight, 1) }
    Shortcut { sequence: "Ctrl+PgUp"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1 && win.actionBound("tab.prev", "Ctrl+PgUp"); onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+Shift+PgDown"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.reorderTab(win, win.activeIsRight, 0, 1) }
    Shortcut { sequence: "Ctrl+Shift+PgUp"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.reorderTab(win, win.activeIsRight, 0, -1) }
    Shortcut { sequence: "Ctrl+W"; enabled: !chooser && !win.anyModalOpen && (win.split || windows.pageCount(win, false) > 1) && win.actionBound("tab.close", "Ctrl+W"); onActivated: windows.handleCloseShortcut(win, win.activeIsRight) }
    // Tab moves the keyboard: sidebar, left pane and its details column
    // (while there's an app to pick there), right pane and its details, and
    // around. Shift+Tab goes back.
    Shortcut { sequence: "Tab"; enabled: !win.typing; onActivated: win.moveKeyboard(1) }
    Shortcut { sequence: "Shift+Backtab"; enabled: !win.typing; onActivated: win.moveKeyboard(-1) }
    function moveKeyboard(step) {
        // A file chooser's bar is the last stop: its name, or its answer.
        const bar = chooserBar.item
        // Each pane, then its details, the same way round whichever has the
        // keyboard.
        const stops = [sidebar]
        const details = []
        for (const pane of split ? [leftPane, rightPane] : [leftPane]) {
            stops.push(pane)
            if (pane.details && pane.details.takesKeyboard) {
                stops.push(pane.details)
                details.push(pane.details)
            }
        }
        if (bar)
            stops.push(bar)
        const here = sidebar.activeFocus ? sidebar : details.find(d => d.hasKeyboard)
                     ?? (bar && bar.hasKeyboard ? bar : activePane)
        const next = stops[(stops.indexOf(here) + step + stops.length) % stops.length]
        if (next === sidebar)
            sidebar.focusSidebar()
        else if (details.includes(next))
            next.focusKeyboard()
        else if (next === bar)
            bar.focusKeyboard()
        else
            next.focusView()
    }

    Item {
        anchors.fill: parent
        enabled: win.settled
        opacity: win.settled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: theme.reduceMotion ? 0 : theme.openDuration; easing.type: Easing.OutCubic } }
        // A file chooser cancels on Escape that nothing inside wanted.
        Keys.enabled: !!chooser
        Keys.onEscapePressed: chooser.cancel()

        // The bar across the top; the panes' path bars draw over it.
        readonly property int barHeight: Math.round(60 * theme.textScale)
        Rectangle {
            width: parent.width
            height: parent.barHeight
            color: theme.background
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(theme.foreground, 0.12) }
        }

        RowLayout {
            anchors.fill: parent
            anchors.bottomMargin: chooserBar.item ? chooserBar.item.barHeight
                                : (!shelfDrawer.shortWindow && shelfDrawer.visualHeight > 0 ? shelfDrawer.visualHeight : 0)
            spacing: 0

            Sidebar {
                id: sidebar
                pane: win.activePane
                compact: win.compactSidebar
                property bool draggingWidth: false
                readonly property int animDuration: draggingWidth || theme.reduceMotion || theme.openDuration <= 0
                    ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
                readonly property int targetWidth: win.distractionFree ? 0
                    : win.compactSidebar ? Math.round(56 * theme.textScale)
                    : Math.round(Math.min(win.width * 0.4, Math.max(154, win.sidebarSize) * theme.textScale))
                visible: !win.distractionFree || width > 0
                clip: true
                Layout.topMargin: parent.parent.barHeight
                Layout.preferredWidth: targetWidth
                Behavior on Layout.preferredWidth { NumberAnimation { duration: sidebar.animDuration; easing.type: Easing.OutCubic } }
                Layout.fillHeight: true
            }
            ResizeHandle {
                visible: !win.distractionFree && !win.compactSidebar
                Layout.topMargin: parent.parent.barHeight
                Layout.fillHeight: true
                implicitWidth: 1
                z: 2
                position: sidebar.width
                onMoved: value => {
                    sidebar.draggingWidth = true
                    win.sidebarSize = Math.max(154, Math.min(win.width * 0.4, value) / theme.textScale)
                    Qt.callLater(() => { sidebar.draggingWidth = false })
                }
                onReset: win.sidebarSize = 190
            }

            Item {
                id: splitArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                property bool draggingSplit: false
                readonly property int splitAnimDuration: draggingSplit || theme.reduceMotion || theme.openDuration <= 0
                    ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
                property real splitReveal: win.split && !win.compactSplit ? 1 : 0
                Behavior on splitReveal { NumberAnimation { duration: splitArea.splitAnimDuration; easing.type: Easing.OutCubic } }
                property real displaySplitH: win.splitRatioHorizontal
                Behavior on displaySplitH { NumberAnimation { duration: splitArea.splitAnimDuration; easing.type: Easing.OutCubic } }
                property real displaySplitV: win.splitRatioVertical
                Behavior on displaySplitV { NumberAnimation { duration: splitArea.splitAnimDuration; easing.type: Easing.OutCubic } }
                readonly property real effectiveSplitH: 1 - (1 - displaySplitH) * splitArea.splitReveal
                readonly property real effectiveSplitV: 1 - (1 - displaySplitV) * splitArea.splitReveal

                Item {
                    id: leftHost
                    readonly property bool shown: !win.compactSplit || !win.activeIsRight
                    visible: shown
                    x: (win.split || splitArea.splitReveal > 0.01) && !win.compactSplit && win.splitOrientation === "horizontal" && LayoutMirroring.enabled
                       ? splitArea.width - width : 0
                    y: 0
                    width: (!win.split && splitArea.splitReveal <= 0.01) || win.compactSplit || win.splitOrientation === "vertical"
                           ? splitArea.width
                           : Math.round((splitArea.width - 1) * splitArea.effectiveSplitH)
                    height: (!win.split && splitArea.splitReveal <= 0.01) || win.compactSplit || win.splitOrientation === "horizontal"
                            ? splitArea.height
                            : Math.round((splitArea.height - 1) * splitArea.effectiveSplitV)
                    TabStrip {
                        id: leftTabStrip
                        objectName: "leftTabStrip"
                        z: 20
                        x: 0
                        y: Math.round(60 * theme.textScale)
                        width: parent.width
                        isRight: false
                        tabModel: null
                    }
                }

                // Draggable, keyboard-adjustable divider between split panes (7.4.1).
                Rectangle {
                    id: splitDivider
                    objectName: "splitDivider"
                    visible: win.split && !win.compactSplit
                    z: 25
                    x: win.splitOrientation === "horizontal"
                       ? (LayoutMirroring.enabled ? splitArea.width - leftHost.width - 1 : leftHost.width) : 0
                    y: win.splitOrientation === "horizontal" ? 0 : leftHost.height
                    width: win.splitOrientation === "horizontal" ? 1 : splitArea.width
                    height: win.splitOrientation === "horizontal" ? splitArea.height : 1
                    color: splitDragArea.containsMouse || splitDragArea.pressed || activeFocus ? theme.accent : Qt.alpha(theme.foreground, 0.12)
                    Accessible.role: Accessible.Separator
                    Accessible.name: qsTr("Split pane divider")

                    Keys.onLeftPressed: if (win.splitOrientation === "horizontal") win.setSplitRatio(win.splitRatioHorizontal - 0.05)
                    Keys.onRightPressed: if (win.splitOrientation === "horizontal") win.setSplitRatio(win.splitRatioHorizontal + 0.05)
                    Keys.onUpPressed: if (win.splitOrientation === "vertical") win.setSplitRatio(win.splitRatioVertical - 0.05)
                    Keys.onDownPressed: if (win.splitOrientation === "vertical") win.setSplitRatio(win.splitRatioVertical + 0.05)

                    MouseArea {
                        id: splitDragArea
                        anchors.fill: parent
                        anchors.margins: -4
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: win.splitOrientation === "horizontal" ? Qt.SplitHCursor : Qt.SplitVCursor
                        onPressed: (mouse) => {
                            if (mouse.button === Qt.RightButton)
                                splitMenu.openAt(null, mapToItem(null, mouse.x, mouse.y))
                        }
                        onPositionChanged: (mouse) => {
                            if (!pressed || !(mouse.buttons & Qt.LeftButton))
                                return
                            const pt = mapToItem(splitArea, mouse.x, mouse.y)
                            splitArea.draggingSplit = true
                            if (win.splitOrientation === "horizontal" && splitArea.width > 1)
                                win.setSplitRatio(pt.x / splitArea.width)
                            else if (win.splitOrientation === "vertical" && splitArea.height > 1)
                                win.setSplitRatio(pt.y / splitArea.height)
                            Qt.callLater(() => { splitArea.draggingSplit = false })
                        }
                        onDoubleClicked: (mouse) => {
                            if (mouse.button === Qt.LeftButton)
                                win.resetSplitRatio()
                        }
                    }

                    StashMenu {
                        id: splitMenu
                        StashMenuItem {
                            text: qsTr("Swap Panes")
                            onTriggered: win.swapPanes()
                        }
                        StashMenuItem {
                            text: win.splitOrientation === "horizontal" ? qsTr("Stack Panes Vertically") : qsTr("Show Panes Side by Side")
                            onTriggered: win.toggleSplitOrientation()
                        }
                        StashMenuItem {
                            text: qsTr("Reset Split Ratio")
                            onTriggered: win.resetSplitRatio()
                        }
                        MenuLine { }
                        StashMenuItem {
                            text: windows.linkedNavActive(win) ? qsTr("Unlink Navigation") : qsTr("Link Navigation")
                            onTriggered: windows.toggleLinkedNav(win)
                        }
                        StashMenuItem {
                            text: qsTr("Compare Folders…")
                            onTriggered: win.openCompare()
                        }
                    }
                }

                Item {
                    id: splitHost
                    readonly property bool shown: win.split && (!win.compactSplit || win.activeIsRight)
                    visible: shown
                    x: win.compactSplit || win.splitOrientation === "vertical" || LayoutMirroring.enabled ? 0 : leftHost.width + 1
                    y: win.compactSplit || win.splitOrientation === "horizontal" ? 0 : leftHost.height + 1
                    width: win.compactSplit || win.splitOrientation === "vertical"
                           ? splitArea.width
                           : Math.max(0, splitArea.width - leftHost.width - 1)
                    height: win.compactSplit || win.splitOrientation === "horizontal"
                            ? splitArea.height
                            : Math.max(0, splitArea.height - leftHost.height - 1)
                    TabStrip {
                        id: rightTabStrip
                        objectName: "rightTabStrip"
                        z: 20
                        x: 0
                        y: Math.round(60 * theme.textScale)
                        width: parent.width
                        isRight: true
                        tabModel: null
                    }
                }

                // Compact-viewport switch pill when both split panes can't fit (7.4.4).
                Rectangle {
                    id: compactSplitSwitch
                    objectName: "compactSplitSwitch"
                    property real reveal: win.compactSplit ? 1 : 0
                    Behavior on reveal { NumberAnimation { duration: theme.reduceMotion || theme.openDuration <= 0 ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2)); easing.type: Easing.OutCubic } }
                    visible: win.compactSplit || reveal > 0.01
                    enabled: win.compactSplit
                    opacity: reveal
                    scale: 0.94 + 0.06 * reveal
                    z: 40
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.margins: 12
                    width: switchLabel.implicitWidth + 24
                    height: Math.round(30 * theme.textScale)
                    radius: Math.min(height / 2, theme.radius > 0 ? height / 2 : 0)
                    color: theme.tooltipBackground
                    border.width: 1
                    border.color: theme.accent
                    StashText {
                        id: switchLabel
                        anchors.centerIn: parent
                        size: 12
                        color: theme.tooltipForeground
                        text: win.activeIsRight ? qsTr("Switch to Left Pane") : qsTr("Switch to Right Pane")
                    }
                    TapHandler {
                        onTapped: {
                            const target = win.activeIsRight ? win.leftPane : win.rightPane
                            if (target) target.focusView()
                        }
                    }
                }
            }
        }

        Loader {
            id: chooserBar
            anchors.fill: parent
            active: !!chooser && !!win.activePane
            sourceComponent: ChooserBar { pane: win.activePane }
        }

        Loader {
            id: help
            anchors.fill: parent
            active: win.helpVisible || opacity > 0
            enabled: win.helpVisible
            opacity: win.helpVisible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: theme.reduceMotion ? 0 : win.helpVisible ? theme.openDuration : theme.closeDuration; easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] } }
            source: "HelpOverlay.qml"
            onLoaded: item.forceActiveFocus()
        }
        Connections {
            target: help.item
            function onDismissed() { win.helpVisible = false }
        }

        ConfirmDialog {
            id: windowConfirm
            anchors.fill: parent
        }

        // Compact Shelf count pill (8.1): visible only when populated, open, or
        // receiving a drag; hidden in portal file choosers.
        Rectangle {
            id: shelfPill
            objectName: "shelfPill"
            readonly property bool shown: !chooser && typeof shelf !== "undefined" && !!shelf
                                          && (shelf.count > 0 || shelf.open || shelfPillDrop.containsDrag)
            property real reveal: shown ? 1 : 0
            Behavior on reveal { NumberAnimation { duration: theme.reduceMotion || theme.openDuration <= 0 ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2)); easing.type: Easing.OutCubic } }
            visible: shown || reveal > 0.01
            enabled: shown
            opacity: reveal
            scale: 0.94 + 0.06 * reveal
            z: 35
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 16
            anchors.bottomMargin: shelfDrawer.visualHeight > 0 ? shelfDrawer.visualHeight + 12
                                : (win.activePane && win.activePane.paneFileOps && win.activePane.paneFileOps.clipboardCount > 0
                                   ? Math.round(32 * theme.textScale) + 12 : 12)
            width: shelfPillRow.implicitWidth + 20
            height: Math.round(30 * theme.textScale)
            radius: theme.radius > 0 ? height / 2 : 0
            color: shelfPillDrop.containsDrag || (typeof shelf !== "undefined" && !!shelf && shelf.open)
                   ? Qt.alpha(theme.accent, 0.22) : theme.tooltipBackground
            border.width: 1
            border.color: shelfPillDrop.containsDrag || (typeof shelf !== "undefined" && !!shelf && shelf.open)
                          ? theme.accent : Qt.alpha(theme.foreground, 0.18)
            Accessible.role: Accessible.Button
            Accessible.name: typeof shelf !== "undefined" && !!shelf ? qsTr("Shelf, %1 items").arg(shelf.count) : qsTr("Shelf")
            Row {
                id: shelfPillRow
                anchors.centerIn: parent
                spacing: 6
                Glyph { name: "folder"; size: 13; color: theme.accent; anchors.verticalCenter: parent.verticalCenter }
                StashText {
                    size: 12
                    color: theme.tooltipForeground
                    text: typeof shelf !== "undefined" && !!shelf ? qsTr("Shelf · %1").arg(shelf.count) : qsTr("Shelf")
                }
            }
            DropArea {
                id: shelfPillDrop
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: (drop) => {
                    if (drop.hasUrls && typeof shelf !== "undefined" && shelf) {
                        shelf.addUrls(drop.urls)
                        drop.accept(Qt.LinkAction)
                    }
                }
            }
            TapHandler {
                onTapped: {
                    if (typeof shelf !== "undefined" && shelf)
                        shelf.open = !shelf.open
                }
            }
        }

        // Nonmodal Shelf drawer below browser (overlay in short windows, 8.1).
        ShelfDrawer {
            id: shelfDrawer
            objectName: "shelfDrawer"
            z: 34
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
        }

        TerminalDrawer {
            id: terminalDrawer
            host: win
            z: 33
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: shelfDrawer.visualHeight > 0 ? shelfDrawer.top : parent.bottom
        }

        Loader {
            id: compareLoader
            anchors.fill: parent
            active: false
            source: "CompareDialog.qml"
        }

        Loader {
            id: paletteLoader
            anchors.fill: parent
            z: 50
            active: false
            source: "CommandPalette.qml"
        }

        Loader {
            id: prefsLoader
            anchors.fill: parent
            z: 51
            active: false
            source: "PreferencesDialog.qml"
        }

        Loader {
            id: tagDialogLoader
            anchors.fill: parent
            z: 52
            active: false
            source: "TagDialog.qml"
        }

        Loader {
            id: smartFolderDialogLoader
            anchors.fill: parent
            z: 53
            active: false
            source: "SmartFolderDialog.qml"
        }

        Loader {
            id: opsPanelLoader
            anchors.fill: parent
            z: 54
            active: false
            source: "OperationsPanel.qml"
        }

        Loader {
            id: duplicatesLoader
            anchors.fill: parent
            z: 55
            active: false
            source: "DuplicatesDialog.qml"
        }

        Loader {
            id: propertiesLoader
            anchors.fill: parent
            z: 56
            active: false
            source: "PropertiesDialog.qml"
        }

        Loader {
            id: storageLoader
            anchors.fill: parent
            z: 57
            active: false
            source: "StorageDialog.qml"
        }

        Loader {
            id: burnLoader
            anchors.fill: parent
            z: 58
            active: false
            source: "BurnDialog.qml"
        }

        Loader {
            id: gitDialogLoader
            anchors.fill: parent
            z: 59
            active: false
            source: "GitDialog.qml"
        }

        Loader {
            id: pluginManagerLoader
            anchors.fill: parent
            z: 60
            active: false
            source: "PluginManagerDialog.qml"
        }

        // Compact process-wide Operations pill when jobs run or need attention (Phase 13.1).
        Rectangle {
            objectName: "opsPill"
            visible: !chooser && typeof opsCenter !== "undefined" && !!opsCenter
                     && (opsCenter.activeCount > 0 || opsCenter.attentionCount > 0)
            z: 36
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 16
            anchors.bottomMargin: shelfDrawer.visualHeight > 0 ? shelfDrawer.visualHeight + 12 : 12
            width: opsPillLabel.implicitWidth + 24
            height: Math.round(30 * theme.textScale)
            radius: theme.radius > 0 ? height / 2 : 0
            color: opsCenter && opsCenter.attentionCount > 0 ? Qt.alpha(theme.yellow, 0.22) : theme.tooltipBackground
            border.width: 1
            border.color: opsCenter && opsCenter.attentionCount > 0 ? theme.yellow : theme.accent
            StashText {
                id: opsPillLabel
                anchors.centerIn: parent
                size: 12
                color: theme.tooltipForeground
                text: typeof opsCenter !== "undefined" && opsCenter
                    ? (opsCenter.attentionCount > 0
                        ? qsTr("Operations · %1 needs attention").arg(opsCenter.attentionCount)
                        : qsTr("Operations · %1 active").arg(opsCenter.activeCount))
                    : ""
            }
            TapHandler { onTapped: win.openOperations() }
        }

        // Obvious way out of distraction-free or hidden path-bar mode (Phase 11.4).
        Rectangle {
            objectName: "distractionFreeExit"
            visible: win.distractionFree || !win.showPathBar
            z: 60
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: 10
            width: dfLabel.implicitWidth + 24
            height: Math.round(28 * theme.textScale)
            radius: theme.radius > 0 ? height / 2 : 0
            color: theme.tooltipBackground
            border.width: 1
            border.color: theme.accent
            StashText {
                id: dfLabel
                anchors.centerIn: parent
                size: 12
                color: theme.tooltipForeground
                text: win.distractionFree ? qsTr("Exit Distraction-Free · Ctrl+Shift+F") : qsTr("Show Path Bar")
            }
            TapHandler {
                onTapped: {
                    win.distractionFree = false
                    win.showPathBar = true
                }
            }
        }
    }
}
