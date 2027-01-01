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
    property bool hoverPeek: false
    property var columnRatios: ({})
    onColumnRatiosChanged: preferences.widths = JSON.stringify(columnRatios)
    Settings {
        id: preferences
        property alias sidebarSize: win.sidebarSize
        property alias hoverPeek: win.hoverPeek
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
        leftPane = pane
        if (!pane)
            return
        pane.parent = leftHost
        pane.anchors.fill = leftHost
        pane.barLeft = Qt.binding(() => sidebar.width + 1)
        pane.tabStripHeight = Qt.binding(() => leftTabStrip.height)
        pane.closable = false
        if (!activePane)
            activePane = pane
    }
    function attachRightPane(pane) {
        if (rightPane === pane)
            return
        if (rightPane && rightPane.closeRequested)
            rightPane.closeRequested.disconnect(closeSplit)
        rightPane = pane
        if (!pane)
            return
        pane.parent = splitHost
        pane.anchors.fill = splitHost
        pane.tabStripHeight = Qt.binding(() => rightTabStrip.height)
        pane.closable = true
        pane.closeRequested.connect(closeSplit)
    }

    readonly property bool activeIsRight: split && activePane === rightPane
    readonly property bool anyModalOpen: (!!activePane && activePane.modalOpen) || (!!rightPane && rightPane.modalOpen) || helpVisible || chooserAsking || windowConfirm.up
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
        windows.closeSplit(win)
        if (leftPane)
            leftPane.focusView()
    }

    Shortcut { sequence: "?"; enabled: !win.typing || win.helpVisible; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Escape"; enabled: win.helpVisible; onActivated: win.helpVisible = false }
    Shortcut { sequence: "Ctrl+Alt+N"; enabled: !win.typing; onActivated: win.openSplit() }
    Shortcut { sequence: "Ctrl+T"; enabled: !chooser && !win.anyModalOpen; onActivated: windows.newTab(win, win.activeIsRight, "", true) }
    Shortcut { sequence: "Ctrl+Shift+T"; enabled: !chooser && !win.anyModalOpen && windows.closedTabCount(win) > 0; onActivated: windows.reopenTab(win, win.activeIsRight) }
    Shortcut { sequence: "Ctrl+Tab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, 1) }
    Shortcut { sequence: "Ctrl+Shift+Tab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+Backtab"; enabled: !chooser && !win.anyModalOpen && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+PgDown"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, 1) }
    Shortcut { sequence: "Ctrl+PgUp"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.cycleTab(win, win.activeIsRight, -1) }
    Shortcut { sequence: "Ctrl+Shift+PgDown"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.reorderTab(win, win.activeIsRight, 0, 1) }
    Shortcut { sequence: "Ctrl+Shift+PgUp"; enabled: !chooser && !win.typing && windows.pageCount(win, win.activeIsRight) > 1; onActivated: windows.reorderTab(win, win.activeIsRight, 0, -1) }
    Shortcut { sequence: "Ctrl+W"; enabled: !chooser && !win.anyModalOpen && (win.split || windows.pageCount(win, false) > 1); onActivated: windows.handleCloseShortcut(win, win.activeIsRight) }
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
            anchors.bottomMargin: chooserBar.item ? chooserBar.item.barHeight : 0
            spacing: 0

            Sidebar {
                id: sidebar
                pane: win.activePane
                Layout.topMargin: parent.parent.barHeight
                Layout.preferredWidth: Math.round(Math.min(win.width * 0.4, Math.max(154, win.sidebarSize) * theme.textScale))
                Layout.fillHeight: true
            }
            ResizeHandle {
                Layout.topMargin: parent.parent.barHeight
                Layout.fillHeight: true
                implicitWidth: 1
                z: 2
                position: sidebar.width
                onMoved: value => win.sidebarSize = Math.max(154, Math.min(win.width * 0.4, value) / theme.textScale)
                onReset: win.sidebarSize = 190
            }

            Item {
                id: leftHost
                Layout.fillWidth: true
                Layout.fillHeight: true
                TabStrip {
                    id: leftTabStrip
                    objectName: "leftTabStrip"
                    z: 20
                    x: 0
                    y: Math.round(60 * theme.textScale)
                    width: parent.width
                    isRight: false
                    tabModel: windows.tabsFor(win, false)
                }
            }

            // openSplit() puts the right pane of a split here. Between the
            // panes the divider runs up through the top bar, so each path
            // reads as belonging to the files below it.
            Rectangle { visible: win.split; Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }
            Item {
                id: splitHost
                visible: win.split
                Layout.fillWidth: true
                Layout.fillHeight: true
                TabStrip {
                    id: rightTabStrip
                    objectName: "rightTabStrip"
                    z: 20
                    x: 0
                    y: Math.round(60 * theme.textScale)
                    width: parent.width
                    isRight: true
                    tabModel: win.split ? windows.tabsFor(win, true) : null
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
    }
}
