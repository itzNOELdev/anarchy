import QtQuick
import Stash 1.0
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import "Format.js" as Format

// Home's folders, pinned folders, views, drives and plugins' sections. The one holding the current folder stays lit while you
// dig into it, so you always know which root you're under.
Rectangle {
    id: sidebar

    color: theme.background
    // A long sidebar scrolls inside itself instead of spilling over the
    // status bar below it.
    clip: true

    // Compact icon-only sidebar mode (Phase 11).
    property bool compact: false
    // Keyboard: Tab moves here from the files and back. ↑ ↓ move between
    // rows, ⏎ (or →, toward the files) opens one and hands the keyboard
    // back to the files, and Delete does what a row's ✕ does.
    property int cursor: 0
    // The pane the sidebar acts on, the one used last, its backend and its file work.
    property var pane
    property var target: pane ? pane.paneBackend : (typeof backend !== "undefined" ? backend : null)
    readonly property var targetFileOps: pane && pane.paneFileOps ? pane.paneFileOps : (typeof fileOps !== "undefined" ? fileOps : null)
    // Stand aside while the pane it acts on has a modal dialog open.
    enabled: !(pane && pane.asking)
    // A place picked here starts the columns at it, rather than at the folders above it.
    function go(path) {
        cancelPending(target)
        if (pane)
            pane.startAt(path)
        target.navigate(path)
    }
    function finish() {
        if (pane)
            pane.focusView()
    }
    // Drives listed but not mounted yet are mounted first, and opened once
    // they are (where they land is only known then), in the pane that asked
    // for them unless it navigated elsewhere in the meantime.
    property var pendingMounts: []
    // A destroyed QObject held inside a plain JS object remains truthy in QML,
    // while every property lookup on it returns undefined.
    function live(obj) { return !!obj && obj.objectName !== undefined }
    function cancelPending(forTarget) {
        const kept = []
        for (const m of pendingMounts) {
            if (!live(m.target) || m.target === forTarget) {
                if (live(m.target) && m.onLeft && m.target.pathChanged)
                    m.target.pathChanged.disconnect(m.onLeft)
            } else {
                kept.push(m)
            }
        }
        pendingMounts = kept
    }
    Component.onDestruction: {
        for (const m of pendingMounts)
            if (live(m.target) && m.onLeft && m.target.pathChanged)
                m.target.pathChanged.disconnect(m.onLeft)
        pendingMounts = []
    }
    function openDrive(drive) {
        if (drive.volume) {
            cancelPending(target)
            const t = target
            const id = drive.identity || ""
            const key = drive.volumeKey || ""
            const onLeft = () => cancelPending(t)
            if (live(t) && t.pathChanged)
                t.pathChanged.connect(onLeft)
            pendingMounts = pendingMounts.concat([{ volume: drive.volume, identity: id, volumeKey: key, pane: pane, target: t, onLeft: onLeft }])
            places.mount(drive.volume, id, key)
        } else {
            go(drive.path)
        }
    }

    // Collapsible section state persisted under [sidebar] in stash.conf.
    // Smart Folders and Tags start collapsed until the user expands them.
    readonly property int slideDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property var collapsedSections: ({ smartFolders: true, tags: true })
    function sectionCollapsed(id) {
        return !!collapsedSections[id]
    }
    function sectionHidden(id) {
        return !sidebar.compact && !!collapsedSections[id]
    }
    function toggleSection(id) {
        const next = Object.assign({}, collapsedSections)
        if (next[id])
            delete next[id]
        else
            next[id] = true
        collapsedSections = next
        sidebarPrefs.collapsedSectionsJson = JSON.stringify(next)
    }
    Settings {
        id: sidebarPrefs
        category: "sidebar"
        property string collapsedSectionsJson: ""
        Component.onCompleted: {
            if (!collapsedSectionsJson)
                return
            try {
                const parsed = JSON.parse(collapsedSectionsJson)
                sidebar.collapsedSections = parsed && typeof parsed === "object" ? parsed : ({ smartFolders: true, tags: true })
            } catch (error) {
                sidebar.collapsedSections = ({ smartFolders: true, tags: true })
            }
        }
    }

    // Something is being dragged over the sidebar (anywhere on it, rows
    // included), so the pin box shows.
    property int dropHovers: 0
    readonly property bool dragging: drop.containsDrag || dropHovers > 0 || pinDrop.containsDrag
    // Each plugin section's rows, then the row for its view.
    function sectionRows(section) { return section.view ? section.rows.concat([section.view]) : section.rows }
    function pluginSectionId(section) { return "plugin:" + (section.id || section.title) }
    function pluginSectionRows(section) { return sectionHidden(pluginSectionId(section)) ? [] : sectionRows(section) }
    readonly property var pluginRows: plugins.sections.reduce((all, section) => all.concat(pluginSectionRows(section)), [])
    readonly property var views: places.views.concat([{ action: "network", icon: "tailnet" }],
        typeof chooser !== "undefined" && chooser ? [] : [{ action: "nearby", icon: "peer" }])
    readonly property var homeVisible: defaultVisible("home") && !sectionHidden("home") ? places.places : []
    readonly property var pinnedVisible: defaultVisible("pinned") && !sectionHidden("pinned") ? places.pinned : []
    readonly property var viewsVisible: defaultVisible("views") && !sectionHidden("views") ? views : []
    readonly property var devicesVisible: defaultVisible("devices") && !sectionHidden("devices") ? places.devices : []
    readonly property var rows: [].concat(homeVisible, pinnedVisible, viewsVisible, devicesVisible, pluginRows)
    readonly property int pinnedAt: homeVisible.length
    readonly property int viewsAt: pinnedAt + pinnedVisible.length
    readonly property int devicesAt: viewsAt + viewsVisible.length
    readonly property int pluginsAt: devicesAt + devicesVisible.length
    // Where a plugin section's rows start in `rows`.
    function sectionAt(index) {
        let at = pluginsAt
        for (let i = 0; i < index; ++i)
            at += pluginSectionRows(plugins.sections[i]).length
        return at
    }
    // A plugin's row is lit anywhere inside what it opens.
    function inside(root) {
        const here = sidebar.target ? sidebar.target.path : ""
        return root.length > 0 && (here === root || here.startsWith(root + "/"))
    }

    function focusSidebar() {
        // Start on the row for where we are (a plugin's item for anywhere
        // in what it opens), or the top.
        let at = 0
        for (let i = 0; i < rows.length; ++i)
            if (rows[i].root !== undefined ? inside(rows[i].root) : !!rows[i].path && rows[i].path === activePath)
                at = i
        cursor = at
        forceActiveFocus()
    }
    function activate(i) {
        const row = rows[i]
        if (!row)
            return
        if (row.action === "nearby") {
            pane.openNearby()
            return
        }
        if (row.action === "network") {
            pane.openNetwork()
            return
        }
        if (row.root !== undefined)
            sidebar.target.open(row.path)
        else
            openDrive(row)
        finish()
    }
    function reveal(item) {
        const y = item.mapToItem(column, 0, 0).y
        if (y < flick.contentY)
            flick.contentY = Math.max(0, y - 20)
        // Going down, the row stops clear of the fade at the foot.
        else if (column.y + y + item.height > flick.contentY + flick.height - fade.height)
            flick.contentY = column.y + y + item.height - flick.height + fade.height
    }

    Keys.onUpPressed: cursor = Math.max(0, cursor - 1)
    Keys.onDownPressed: cursor = Math.min(rows.length - 1, cursor + 1)
    Keys.onReturnPressed: (event) => { if (!openDriveMenu(event)) activate(cursor) }
    Keys.onEnterPressed: (event) => { if (!openDriveMenu(event)) activate(cursor) }
    // The way to the files: left, when mirrored.
    Keys.onRightPressed: if (!LayoutMirroring.enabled) activate(cursor)
    Keys.onLeftPressed: if (LayoutMirroring.enabled) activate(cursor)
    Keys.onEscapePressed: finish()
    // A pinned folder is unpinned, a plugin's item taken off the sidebar.
    Keys.onDeletePressed: {
        const row = rows[cursor]
        if (cursor >= pinnedAt && cursor < viewsAt)
            places.unpin(row.path)
        else if (row && row.forgettable)
            plugins.forget(row.plugin, row.id)
    }
    // Rows taken away under the keyboard leave it on the last one.
    onRowsChanged: cursor = Math.max(0, Math.min(cursor, rows.length - 1))

    // Alt+⏎ (or the Menu key) on a drive, a folder of Home or Pinned, or
    // Recents opens its menu beside it; the files' menu stands aside for it.
    readonly property var keyedDrive: activeFocus && cursor >= devicesAt && cursor < pluginsAt
                                      ? driveRows.itemAt(cursor - devicesAt) : null
    readonly property var keyedPlace: !activeFocus ? null
                                    : cursor < pinnedAt ? homeRows.itemAt(cursor)
                                    : cursor < viewsAt ? pinRows.itemAt(cursor - pinnedAt) : null
    readonly property var keyedView: activeFocus && cursor >= viewsAt && cursor < devicesAt
                                    ? viewRows.itemAt(cursor - viewsAt)
                                    : null
    function menuKey(event) {
        return ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.AltModifier))
            || event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))
    }
    Keys.onShortcutOverride: (event) => event.accepted = menuKey(event) &&
        (keyedDrive !== null || keyedPlace !== null ||
         (keyedView !== null && keyedView.modelData.icon === "recent"))
    // Return has its own handler, which Keys calls before this one.
    Keys.onPressed: (event) => event.accepted = openDriveMenu(event)
    function showPlaceMenu(row, isPinned, near, at, openedWithShift) {
        placeMenuLoader.active = true
        placeMenuLoader.item.show(row, isPinned, near, at, openedWithShift === true)
    }
    function showDriveMenu(row, near, at) {
        driveMenuLoader.active = true
        driveMenuLoader.item.show(row, near, at)
    }
    function openDriveMenu(event) {
        if (!menuKey(event))
            return false
        if (keyedDrive)
            showDriveMenu(keyedDrive.modelData, keyedDrive)
        else if (keyedPlace)
            showPlaceMenu(keyedPlace.modelData, cursor >= pinnedAt, keyedPlace, null,
                          event.key === Qt.Key_F10 && !!(event.modifiers & Qt.ShiftModifier))
        else if (keyedView && keyedView.modelData.icon === "recent")
            showRecentMenu(keyedView)
        else
            return false
        return true
    }
    function showRecentMenu(near, at) {
        recentMenuLoader.active = true
        recentMenuLoader.item.show(near, at)
    }

    Loader {
        id: placeMenuLoader
        active: false
        visible: false
        source: "PlaceMenu.qml"
    }
    Connections {
        target: placeMenuLoader.item
        function onRenameRequested(path) { if (sidebar.pane) sidebar.pane.renameFolder(path) }
        function onDeleteRequested(path) { if (sidebar.pane) sidebar.pane.confirmDelete([path]) }
        function onTrashRequested(path) { sidebar.targetFileOps.trash([path]) }
        function onMovePinRequested(path, destination) { sidebar.movePlace(path, destination, placeMenuLoader.item.pinned) }
        function onOpenInTabRequested(path, activate) {
            const win = sidebar.Window.window
            if (win && typeof windows !== "undefined")
                windows.newTab(win, win.activeIsRight === true, path, activate)
        }
    }

    function defaultVisible(id) {
        if (typeof sidebarConfig === "undefined" || !sidebarConfig)
            return true
        void sidebarConfig.revision
        return sidebarConfig.isDefaultVisible(id)
    }
    function labelFor(path, fallback) {
        if (typeof sidebarConfig === "undefined" || !sidebarConfig || !path)
            return fallback
        void sidebarConfig.revision
        const ov = sidebarConfig.labelOverride(path)
        return ov ? ov : fallback
    }
    function tagColor(name) {
        switch (name) {
        case "red": return theme.red
        case "orange": return "#d9822b"
        case "yellow": return theme.yellow
        case "green": return theme.green
        case "cyan": return theme.cyan
        case "magenta": return theme.magenta
        default: return theme.accent
        }
    }
    function openSmartFolder(sf) {
        if (!sf || !sidebar.target)
            return
        const root = (sf.roots && sf.roots.length > 0 && sf.roots[0]) ? sf.roots[0] : places.home
        sidebar.target.folder.searchScope = "below"
        if (sf.sort)
            sidebar.target.chooseSort(sf.sort)
        sidebar.go(root)
        sidebar.target.folder.query = sf.query || ""
        sidebar.finish()
    }
    function openTagFilter(tag) {
        if (!tag || !sidebar.target)
            return
        sidebar.target.folder.searchScope = "home"
        sidebar.target.folder.query = "tag:\"" + tag.name + "\""
        sidebar.finish()
    }

    component OrderedPlace: PlaceRow {
        id: pinRow
        required property bool pinned
        readonly property var section: pinned ? pinRows : homeRows
        required property var modelData
        required property int index
        rowIndex: (pinned ? sidebar.pinnedAt : 0) + index
        dropPath: modelData.path
        text: sidebar.labelFor(modelData.path, modelData.name)
        glyph: modelData.icon
        active: sidebar.activePath === modelData.path
        onClicked: sidebar.go(modelData.path)
        dismissText: pinned ? qsTr("Unpin") : ""
        onDismissed: places.unpin(pinRow.modelData.path)

        readonly property Item pinOver: pinDrag.active ? sidebar.rowAt(pinDrag.centroid.scenePosition, section) : null
        opacity: pinDrag.active ? 0.5 : 1
        DragHandler {
            id: pinDrag
            enabled: pinRow.section.count > 1
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            cursorShape: Qt.ClosedHandCursor
            onActiveChanged: sidebar.draggedPin = active ? pinRow : null
            onGrabChanged: (transition, point) => {
                if (transition !== PointerDevice.UngrabExclusive)
                    return
                const destination = sidebar.rowAt(point.scenePosition, pinRow.section)
                // Reordering replaces the rows after the grab is released.
                if (destination && destination !== pinRow)
                    Qt.callLater(sidebar.movePlace, pinRow.modelData.path, destination.modelData.path, pinRow.pinned)
            }
        }
        Rectangle {
            visible: sidebar.draggedPin !== null && sidebar.draggedPin !== pinRow
                     && sidebar.draggedPin.pinOver === pinRow
            width: parent.width
            height: 2
            y: visible && sidebar.draggedPin.index < pinRow.index ? parent.height - height : 0
            color: theme.accent
        }
        TapHandler {
            acceptedButtons: Qt.MiddleButton
            enabled: typeof chooser === "undefined" || !chooser
            onTapped: {
                const win = sidebar.Window.window
                if (win && typeof windows !== "undefined")
                    windows.newTab(win, win.activeIsRight === true, pinRow.modelData.path, false)
            }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: (point) => sidebar.showPlaceMenu(pinRow.modelData, pinRow.pinned, null, point.scenePosition)
        }
    }

    property Item draggedPin: null
    function rowAt(scenePosition, section) {
        if (!flick.contains(flick.mapFromItem(null, scenePosition)))
            return null
        const y = column.mapFromItem(null, scenePosition).y
        for (let i = 0; i < section.count; ++i) {
            const row = section.itemAt(i)
            if (!row)
                continue
            const bottom = row.y + row.height + (i + 1 < section.count ? column.spacing : 0)
            if (y >= row.y && y < bottom)
                return row
        }
        return null
    }
    function movePlace(path, destination, pinned) {
        const keepCursor = rows[cursor]?.path === path
        const moved = pinned ? places.movePin(path, destination) : places.moveHome(path, destination)
        if (moved && keepCursor) {
            const at = (pinned ? places.pinned : places.places).findIndex(row => row.path === path)
            if (at >= 0) cursor = (pinned ? pinnedAt : 0) + at
        }
    }

    Loader {
        id: recentMenuLoader
        active: false
        visible: false
        source: "RecentMenu.qml"
    }
    Connections {
        target: recentMenuLoader.item
        function onClearRequested() { sidebar.target.clearRecents() }
    }

    Loader {
        id: driveMenuLoader
        active: false
        visible: false
        source: "DriveMenu.qml"
    }
    Connections {
        target: driveMenuLoader.item
        function onOpenRequested(drive) { sidebar.openDrive(drive); sidebar.finish() }
        function onFormatRequested(disk) { if (sidebar.pane) sidebar.pane.openFormat(disk) }
    }

    // The deepest place the current folder sits under.
    readonly property string activePath: {
        let best = ""
        const here = sidebar.target ? sidebar.target.path : ""
        for (const list of [places.places, places.pinned, places.views, places.devices,
                            plugins.sections.filter(section => section.view).map(section => section.view)]) {
            for (const p of list) {
                if (p.path && p.path !== "/" && (here === p.path || here.startsWith(p.path + "/")) && p.path.length > best.length)
                    best = p.path
            }
        }
        return best
    }

    // Sidebar operations report their failures where the files are; an
    // unmounted drive picked here opens in the pane that asked for it.
    Connections {
        target: places
        function onFailed(message) { sidebar.target.showMessage(message) }
        function onMounted(volume, root, identity, volumeKey) {
            const kept = []
            const matched = []
            for (const m of sidebar.pendingMounts) {
                if (!sidebar.live(m.target))
                    continue
                const sameId = !identity || !m.identity || m.identity === identity
                const sameKey = !volumeKey || !m.volumeKey || m.volumeKey === volumeKey
                if (m.volume !== volume || !sameId || !sameKey) {
                    kept.push(m)
                } else {
                    if (m.onLeft && m.target.pathChanged)
                        m.target.pathChanged.disconnect(m.onLeft)
                    matched.push(m)
                }
            }
            sidebar.pendingMounts = kept
            if (!root)
                return
            for (const m of matched) {
                if (sidebar.live(m.target)) {
                    if (sidebar.live(m.pane))
                        m.pane.startAt(root)
                    m.target.navigate(root)
                }
            }
        }
    }

    component SectionLabel: Rectangle {
        id: heading
        property string sectionId: ""
        property string text: ""
        property string glyph: ""
        property color textColor: theme.secondaryForeground
        property bool collapsed: sectionId.length > 0 ? sidebar.sectionCollapsed(sectionId) : false
        property bool labelToggles: true
        default property alias trailing: trailingActions.data
        signal labelClicked()
        signal toggleRequested()

        readonly property bool headingHovered: (headingHover.hovered || chevronBtn.hovered) && InputMode.pointer

        Layout.fillWidth: true
        Layout.topMargin: 21
        Layout.leftMargin: 0
        Layout.rightMargin: 0
        Layout.bottomMargin: 3
        implicitHeight: Math.round(28 * theme.textScale)
        radius: Math.min(4, theme.radius)
        color: headingHovered ? Qt.alpha(theme.foreground, 0.06) : "transparent"
        Behavior on color { ColorAnimation { duration: theme.reduceMotion ? 0 : 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 4
            spacing: 2

            Item {
                id: headingLead
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                RowLayout {
                    anchors.fill: parent
                    spacing: 7
                    Glyph {
                        id: headingIcon
                        visible: heading.glyph.length > 0
                        name: heading.glyph
                        size: 13
                        opacity: heading.collapsed || heading.headingHovered || heading.textColor === theme.accent ? 0.95 : 0.72
                        color: heading.headingHovered ? theme.foreground : heading.textColor
                    }
                    StashText {
                        id: headingText
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        color: heading.headingHovered ? theme.foreground : heading.textColor
                        size: 12
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        text: heading.text
                    }
                }
                Accessible.role: Accessible.Button
                Accessible.name: heading.labelToggles
                    ? (heading.collapsed ? qsTr("Expand %1").arg(heading.text) : qsTr("Collapse %1").arg(heading.text))
                    : heading.text
                HoverHandler {
                    id: headingHover
                    cursorShape: Qt.PointingHandCursor
                }
                TapHandler {
                    onTapped: {
                        if (heading.labelToggles) {
                            heading.sectionId.length > 0 ? sidebar.toggleSection(heading.sectionId) : heading.toggleRequested()
                        } else {
                            heading.labelClicked()
                        }
                    }
                }
            }
            Row {
                id: trailingActions
                spacing: 0
            }
            AbstractButton {
                id: chevronBtn
                implicitWidth: Math.round(22 * theme.textScale)
                implicitHeight: Math.round(22 * theme.textScale)
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                Accessible.role: Accessible.Button
                Accessible.name: heading.collapsed
                    ? qsTr("Expand %1").arg(heading.text)
                    : qsTr("Collapse %1").arg(heading.text)
                onClicked: heading.sectionId.length > 0 ? sidebar.toggleSection(heading.sectionId) : heading.toggleRequested()
                background: Rectangle {
                    radius: Math.min(4, theme.radius)
                    color: chevronBtn.hovered && InputMode.pointer ? Qt.alpha(theme.foreground, 0.08) : "transparent"
                }
                contentItem: Item {
                    Glyph {
                        anchors.centerIn: parent
                        name: sidebar.LayoutMirroring.enabled ? "back" : "forward"
                        size: 10
                        rotation: heading.collapsed ? 0 : (sidebar.LayoutMirroring.enabled ? -90 : 90)
                        opacity: heading.collapsed || heading.headingHovered ? 0.95 : 0.45
                        color: heading.collapsed || heading.headingHovered ? theme.foreground : theme.secondaryForeground
                        Behavior on rotation {
                            NumberAnimation {
                                duration: sidebar.slideDuration
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }
            }
        }
    }

    component CollapsibleBody: Item {
        id: body
        property bool open: true
        default property alias content: inner.data
        property real reveal: open ? 1 : 0
        Behavior on reveal {
            NumberAnimation {
                duration: sidebar.slideDuration
                easing.type: Easing.OutCubic
            }
        }
        Layout.fillWidth: true
        implicitHeight: Math.round(inner.implicitHeight * reveal)
        visible: open || reveal > 0.01
        enabled: open
        clip: true
        ColumnLayout {
            id: inner
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            spacing: 1
        }
    }

    component PlaceRow: AbstractButton {
        id: row
        property string glyph
        property color dotColor: "transparent"
        property bool active: false
        property bool dimmed: false
        // Position in `sidebar.rows`, so the keyboard highlight and scroll-into-view
        // stay inside the row instead of repeating on every section.
        property int rowIndex: -1
        readonly property bool pointerHovered: row.hovered && InputMode.pointer
        readonly property bool focusedRow: rowIndex >= 0 && sidebar.activeFocus && sidebar.cursor === rowIndex
        readonly property bool keyed: focusedRow && InputMode.keyboard
        onFocusedRowChanged: if (focusedRow) sidebar.reveal(this)
        // Files dropped here go into this folder, or into the trash.
        property string dropPath
        property bool dropTrashes: false
        readonly property bool dropHover: rowDrop.containsDrag
        // Its highlight for the drag, which blinks before the row springs open.
        readonly property bool dropLit: rowDrop.lit
        property bool hoverCounted: false
        onDropHoverChanged: {
            if (dropHover === hoverCounted)
                return
            hoverCounted = dropHover
            sidebar.dropHovers += dropHover ? 1 : -1
        }
        Component.onDestruction: {
            if (hoverCounted) {
                hoverCounted = false
                sidebar.dropHovers--
            }
        }
        // Optional trailing close button (unpin, or remove a plugin's item), shown
        // while hovered or on the keyboard's row.
        property string dismissText
        signal dismissed()
        property string status
        property color statusColor
        // A quiet second line under the name, for what's too long to sit
        // beside it in the narrow sidebar.
        property string detail
        // Room at the row's far end (its left, when mirrored), for the dismiss
        // button over it. Padding isn't mirrored by itself.
        readonly property real endPadding: dismiss.visible ? dismiss.implicitWidth + 6 : 14
        // What a plugin says about this folder: a status, and an icon of
        // its own.
        readonly property var mark: dropPath.length > 0 ? plugins.marks[dropPath] : undefined

        Layout.fillWidth: true
        implicitHeight: detail.length > 0
                        ? Math.max(44, Math.round(40 * theme.textScale), Math.ceil(implicitContentHeight) + 8)
                        : Math.max(34, Math.round(28 * theme.textScale), Math.ceil(implicitContentHeight) + 8)
        leftPadding: sidebar.compact ? 0 : (mirrored ? endPadding : 14)
        rightPadding: sidebar.compact ? 0 : (mirrored ? 14 : endPadding)
        hoverEnabled: true
        focusPolicy: Qt.NoFocus
        Accessible.name: text

        background: Rectangle {
            radius: Math.min(4, theme.radius)
            color: row.active || row.dropLit ? Qt.alpha(theme.accent, 0.16)
                 : row.pointerHovered && row.enabled ? Qt.alpha(theme.foreground, 0.06) : "transparent"
            border.width: row.dropLit ? 2 : row.keyed ? 1 : 0
            border.color: theme.accent
        }

        ItemDrop {
            id: rowDrop
            folder: row.dropPath
            trashes: row.dropTrashes
            ops: sidebar.targetFileOps
            onOpened: row.clicked()
        }
        contentItem: RowLayout {
            spacing: sidebar.compact ? 0 : 14
            // Tag color dot (used by the Tags section so it aligns identically
            // to glyphs in both full and compact icon-only sidebar modes).
            Item {
                visible: row.dotColor.a > 0
                Layout.alignment: Qt.AlignVCenter | (sidebar.compact ? Qt.AlignHCenter : Qt.AlignLeft)
                Layout.fillWidth: sidebar.compact
                implicitWidth: 20
                implicitHeight: 20
                Rectangle {
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    radius: 5
                    color: row.dotColor
                }
            }
            // Kept in its place, but empty, while the row shows a button
            // over it. A plugin's mark can give the row an icon of its own.
            Glyph {
                visible: row.dotColor.a === 0
                Layout.alignment: Qt.AlignVCenter | (sidebar.compact ? Qt.AlignHCenter : Qt.AlignLeft)
                Layout.fillWidth: sidebar.compact
                name: row.mark && row.mark.icon ? row.mark.icon : row.glyph
                symbolic: true
                size: 20
                opacity: !row.glyph ? 0 : row.dimmed && !row.pointerHovered && !row.keyed ? 0.65 : 1
                color: row.active ? theme.brightForeground
                     : row.dimmed && !row.pointerHovered && !row.keyed ? theme.secondaryForeground : theme.foreground
            }
            ColumnLayout {
                visible: !sidebar.compact
                Layout.fillWidth: true
                spacing: 2
                // Set, so that they're mirrored: left as they are, Latin
                // text would follow its own script and stay on the left.
                StashText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: row.text
                    elide: Text.ElideRight
                    color: row.active ? theme.brightForeground
                         : row.dimmed && !row.pointerHovered && !row.keyed ? theme.secondaryForeground : theme.foreground
                }
                StashText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    visible: row.detail.length > 0
                    text: row.detail
                    elide: Text.ElideRight
                    color: theme.secondaryForeground
                    size: 11
                }
            }
            StashText {
                readonly property string said: row.mark ? row.mark.status : row.status
                visible: !sidebar.compact && said.length > 0
                text: said
                color: !row.mark ? row.statusColor : row.mark.tone === "error" ? theme.red
                     : row.mark.tone === "warning" ? theme.yellow : theme.secondaryForeground
                size: 11
            }
        }
        StashToolTip {
            visible: sidebar.compact && row.hovered && InputMode.pointer
            delay: 300
            text: row.text
        }
        IconButton {
            id: dismiss
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: Math.round(28 * theme.textScale)
            implicitHeight: Math.round(28 * theme.textScale)
            visible: !sidebar.compact && row.dismissText.length > 0 && (row.pointerHovered || pointerHovered || row.keyed)
            glyph: "close"
            text: row.dismissText
            onClicked: row.dismissed()
        }
    }

    // Notices a drag over the sidebar, to show the pin box; rows and the
    // box take the drop itself.
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
    }

    // Once there's a pane for them to act on (hidden in compact icon-only mode).
    Loader {
        id: viewButtons
        active: !!sidebar.pane && !sidebar.compact
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        sourceComponent: ViewButtons { pane: sidebar.pane }
    }

    // Rows scrolling off the bottom fade out above the buttons.
    Rectangle {
        id: fade
        z: 1
        anchors.left: flick.left
        anchors.right: flick.right
        anchors.bottom: flick.bottom
        height: 28
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(sidebar.color, 0) }
            GradientStop { position: 1; color: sidebar.color }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        // A long sidebar scrolls to just above the buttons at its foot,
        // with room under the last row for the fade there.
        anchors.bottomMargin: viewButtons.item ? viewButtons.implicitHeight + viewButtons.anchors.bottomMargin * 2 : 0
        contentHeight: column.implicitHeight + 20 + fade.height
        clip: true
        acceptedButtons: Qt.NoButton
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: column
            x: sidebar.compact ? 6 : 12
            y: 20
            width: sidebar.compact ? sidebar.width - 12 : sidebar.width - 24
            spacing: 1

            // Every section heading behaves identically: click anywhere on it to collapse or expand.
            SectionLabel {
                Layout.topMargin: 0
                visible: !sidebar.compact && sidebar.defaultVisible("home")
                sectionId: "home"
                glyph: "home"
                text: qsTr("Home")
                textColor: sidebar.target && sidebar.target.path === places.home ? theme.accent : theme.secondaryForeground
            }
            CollapsibleBody {
                open: sidebar.defaultVisible("home") && !sidebar.sectionHidden("home")
                Repeater {
                    id: homeRows
                    model: sidebar.defaultVisible("home") ? places.places : []
                    OrderedPlace { pinned: false }
                }
            }

            // Pinned folders from anywhere, kept in Stash's bookmarks. While a
            // folder is dragged over the sidebar, the section shows (even
            // empty) as the place to drop it.
            SectionLabel {
                sectionId: "pinned"
                glyph: "pin"
                text: qsTr("Pinned")
                visible: !sidebar.compact && sidebar.defaultVisible("pinned") && (places.pinned.length > 0 || sidebar.dragging)
            }
            CollapsibleBody {
                open: sidebar.defaultVisible("pinned") && !sidebar.sectionHidden("pinned")
                Repeater {
                    id: pinRows
                    model: sidebar.defaultVisible("pinned") ? places.pinned : []
                    OrderedPlace { pinned: true }
                }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: Math.max(34, Math.round(28 * theme.textScale), Math.ceil(dropPinLabel.implicitHeight) + 10)
                visible: sidebar.dragging
                color: Qt.alpha(theme.accent, pinDrop.containsDrag ? 0.22 : 0.08)
                border.width: pinDrop.containsDrag ? 2 : 1
                border.color: theme.accent
                radius: Math.min(4, theme.radius)
                StashText {
                    id: dropPinLabel
                    anchors.centerIn: parent
                    text: qsTr("Drop to pin")
                    color: theme.accent
                    size: 12
                }
                DropArea {
                    id: pinDrop
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: (drop) => {
                        for (const path of fileOps.localPaths(drop.urls)) {
                            const problem = places.pin(path)
                            if (problem.length > 0)
                                sidebar.target.showMessage(problem)
                        }
                        drop.accept(drop.supportedActions & Qt.LinkAction ? Qt.LinkAction : drop.proposedAction)
                    }
                }
            }

            // Views: lists that aren't a folder of their own.
            SectionLabel {
                sectionId: "views"
                glyph: "grid"
                text: qsTr("Views")
                visible: !sidebar.compact && sidebar.defaultVisible("views")
            }
            CollapsibleBody {
                open: sidebar.defaultVisible("views") && !sidebar.sectionHidden("views")
                Repeater {
                    id: viewRows
                    model: sidebar.defaultVisible("views") ? sidebar.views : []
                    PlaceRow {
                        id: viewRow
                        required property var modelData
                        required property int index
                        rowIndex: sidebar.sectionHidden("views") ? -1 : sidebar.viewsAt + index
                        dropTrashes: modelData.icon === "trash"
                        text: modelData.action === "network" ? qsTr("Network")
                            : modelData.action === "nearby" ? qsTr("LocalSend")
                            : modelData.icon === "trash" ? qsTr("Trash") : qsTr("Recents")
                        glyph: modelData.icon
                        active: sidebar.activePath === modelData.path
                        onClicked: modelData.action ? sidebar.activate(rowIndex) : sidebar.go(modelData.path)
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            enabled: viewRow.modelData.icon === "recent"
                            onTapped: (point) => sidebar.showRecentMenu(null, point.scenePosition)
                        }
                    }
                }
            }

            // Each drive says how much is free under its name, where there's
            // room for it, and while it's hovered or has the keyboard its icon
            // becomes the button that ejects (or mounts) it. Right-clicked, it
            // has a menu of what else can be done to it.
            SectionLabel {
                sectionId: "devices"
                glyph: "drive"
                text: qsTr("Devices")
                visible: !sidebar.compact && sidebar.defaultVisible("devices") && places.devices.length > 0
            }
            CollapsibleBody {
                open: sidebar.defaultVisible("devices") && !sidebar.sectionHidden("devices")
                Repeater {
                    id: driveRows
                    model: sidebar.defaultVisible("devices") ? places.devices : []
                    PlaceRow {
                        id: driveRow
                        required property var modelData
                        required property int index
                        readonly property bool unmounted: !!modelData.volume
                        readonly property bool mounting: unmounted
                            && ((places.mounting !== undefined && places.mounting[modelData.volume] !== undefined
                                 && (!modelData.identity || places.mounting[modelData.volume].identity === modelData.identity)
                                 && (!modelData.volumeKey || places.mounting[modelData.volume].volumeKey === modelData.volumeKey))
                                || sidebar.pendingMounts.some(m => m.volume === modelData.volume
                                                                   && (!m.identity || !modelData.identity || m.identity === modelData.identity)
                                                                   && (!m.volumeKey || !modelData.volumeKey || m.volumeKey === modelData.volumeKey)))
                        rowIndex: sidebar.sectionHidden("devices") ? -1 : sidebar.devicesAt + index
                        dropPath: modelData.path
                        text: modelData.name
                        glyph: eject.visible || mounting ? "" : modelData.icon
                        active: !!modelData.path && sidebar.activePath === modelData.path
                        dimmed: unmounted && !eject.pointerHovered && !mounting
                        onClicked: sidebar.openDrive(modelData)
                        detail: {
                            const freeText = modelData.free < 0 ? "" : Format.free(modelData.free)
                            // Group partitions beneath their physical drive label when available (Phase 11.3).
                            const diskName = modelData.disk ? String(modelData.disk).split("/").pop() : ""
                            const sameDiskCount = diskName ? places.devices.filter(d => d.disk === modelData.disk).length : 0
                            if (sameDiskCount > 1 && diskName)
                                return freeText ? (diskName + " · " + freeText) : diskName
                            return freeText
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: (point) => sidebar.showDriveMenu(driveRow.modelData, null, point.scenePosition)
                        }
                        IconButton {
                            id: eject
                            // Where the drive's own icon is, centered on it.
                            anchors.left: parent.left
                            anchors.leftMargin: driveRow.leftPadding + Math.round(9 * theme.textScale) - width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: Math.round(28 * theme.textScale)
                            implicitHeight: Math.round(28 * theme.textScale)
                            visible: !driveRow.mounting && (driveRow.unmounted || driveRow.modelData.release !== "")
                                     && (driveRow.pointerHovered || pointerHovered || driveRow.keyed)
                            glyph: driveRow.unmounted ? "mount" : "eject"
                            text: driveRow.unmounted ? qsTr("Mount")
                                : (driveRow.modelData.release === "eject" ? qsTr("Eject") : qsTr("Unmount"))
                            onClicked: driveRow.unmounted
                                ? sidebar.openDrive(driveRow.modelData)
                                : places.eject(driveRow.modelData.path, driveRow.modelData.identity)
                        }
                        Spinner {
                            id: mountingSpinner
                            objectName: "mountSpinner"
                            anchors.centerIn: eject
                            visible: driveRow.mounting
                            color: theme.foreground
                        }
                    }
                }

                // Saved disconnected network shares with explicit user-initiated reconnect (Phase 11.3).
                Repeater {
                    model: {
                        if (!sidebar.defaultVisible("devices") || !sidebar.target || !sidebar.target.savedServers)
                            return []
                        return sidebar.target.savedServers()
                    }
                    PlaceRow {
                        id: savedServerRow
                        required property string modelData
                        text: modelData
                        glyph: "network"
                        dimmed: true
                        status: qsTr("Reconnect")
                        statusColor: theme.secondaryForeground
                        onClicked: if (sidebar.target) { sidebar.target.goTyped(savedServerRow.modelData); sidebar.finish() }
                    }
                }
            }

            // Plugins' sections: their items, or the ones opened lately,
            // then the row for the view of them all.
            Repeater {
                model: plugins.sections
                ColumnLayout {
                    id: section
                    required property var modelData
                    required property int index
                    readonly property int at: sidebar.sectionAt(index)
                    Layout.fillWidth: true
                    spacing: 1
                    SectionLabel {
                        visible: !sidebar.compact
                        sectionId: sidebar.pluginSectionId(section.modelData)
                        glyph: section.modelData.icon || "package"
                        text: section.modelData.title
                    }
                    CollapsibleBody {
                        open: !sidebar.sectionHidden(sidebar.pluginSectionId(section.modelData))
                        Repeater {
                            model: section.modelData.rows
                            PlaceRow {
                                id: itemRow
                                required property var modelData
                                required property int index
                                rowIndex: sidebar.sectionHidden(sidebar.pluginSectionId(section.modelData)) ? -1 : section.at + index
                                dropPath: modelData.folder
                                text: modelData.name
                                glyph: modelData.icon
                                active: sidebar.inside(modelData.root)
                                onClicked: sidebar.target.open(modelData.path)
                                dismissText: modelData.forgettable ? qsTr("Remove from the sidebar") : ""
                                onDismissed: plugins.forget(itemRow.modelData.plugin, itemRow.modelData.id)
                            }
                        }
                        PlaceRow {
                            visible: !!section.modelData.view
                            rowIndex: sidebar.sectionHidden(sidebar.pluginSectionId(section.modelData)) ? -1 : section.at + section.modelData.rows.length
                            text: section.modelData.view ? section.modelData.view.name : ""
                            glyph: section.modelData.view ? section.modelData.view.icon : ""
                            active: sidebar.activePath === (section.modelData.view ? section.modelData.view.path : "")
                            // How many there are, quietly.
                            status: section.modelData.view ? section.modelData.view.count.toLocaleString(Qt.locale(), "f", 0) : ""
                            statusColor: theme.secondaryForeground
                            onClicked: sidebar.go(section.modelData.view.path)
                        }
                    }
                }
            }

            // Smart Folders (Phase 10.8): saved rules only, never duplicate file lists.
            SectionLabel {
                visible: !sidebar.compact && typeof smartFolders !== "undefined" && !!smartFolders && sidebar.defaultVisible("smartFolders")
                sectionId: "smartFolders"
                glyph: "filter"
                text: qsTr("Smart Folders")
                IconButton {
                    glyph: "add"
                    glyphSize: 13
                    implicitWidth: Math.round(22 * theme.textScale)
                    implicitHeight: Math.round(22 * theme.textScale)
                    text: qsTr("New smart folder")
                    onClicked: {
                        const win = sidebar.Window.window
                        if (win && win.openSmartFolderDialog)
                            win.openSmartFolderDialog(null)
                    }
                }
            }
            CollapsibleBody {
                open: typeof smartFolders !== "undefined" && !!smartFolders && sidebar.defaultVisible("smartFolders") && !sidebar.sectionHidden("smartFolders")
                Repeater {
                    model: typeof smartFolders !== "undefined" && smartFolders && sidebar.defaultVisible("smartFolders") ? smartFolders : []
                    PlaceRow {
                        id: sfRow
                        required property var modelData
                        text: modelData.name
                        glyph: "search"
                        onClicked: sidebar.openSmartFolder(modelData)
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: (point) => {
                                smartFolderMenu.targetItem = sfRow.modelData
                                smartFolderMenu.openAt(null, point.scenePosition)
                            }
                        }
                    }
                }
            }
            StashMenu {
                id: smartFolderMenu
                property var targetItem: null
                StashMenuItem {
                    text: qsTr("Open")
                    onTriggered: sidebar.openSmartFolder(smartFolderMenu.targetItem)
                }
                StashMenuItem {
                    text: qsTr("Edit Smart Folder…")
                    onTriggered: {
                        const win = sidebar.Window.window
                        if (win && win.openSmartFolderDialog && smartFolderMenu.targetItem)
                            win.openSmartFolderDialog(smartFolderMenu.targetItem)
                    }
                }
                StashMenuItem {
                    text: smartFolderMenu.targetItem && smartFolderMenu.targetItem.pinned ? qsTr("Unpin") : qsTr("Pin")
                    onTriggered: if (typeof smartFolders !== "undefined" && smartFolders && smartFolderMenu.targetItem)
                        smartFolders.setPinned(smartFolderMenu.targetItem.id, !smartFolderMenu.targetItem.pinned)
                }
                StashMenuItem {
                    text: qsTr("Duplicate")
                    onTriggered: if (typeof smartFolders !== "undefined" && smartFolders && smartFolderMenu.targetItem)
                        smartFolders.duplicate(smartFolderMenu.targetItem.id)
                }
                MenuLine { }
                StashMenuItem {
                    text: qsTr("Delete Rule")
                    onTriggered: if (typeof smartFolders !== "undefined" && smartFolders && smartFolderMenu.targetItem)
                        smartFolders.remove(smartFolderMenu.targetItem.id)
                }
            }

            // Tags (Phase 10.6): click a tag to filter Home by tag:<name>.
            SectionLabel {
                visible: !sidebar.compact && typeof tagStore !== "undefined" && !!tagStore && sidebar.defaultVisible("tags")
                sectionId: "tags"
                glyph: "tag"
                text: qsTr("Tags")
                IconButton {
                    glyph: "palette"
                    glyphSize: 12
                    implicitWidth: Math.round(22 * theme.textScale)
                    implicitHeight: Math.round(22 * theme.textScale)
                    text: qsTr("Manage tags")
                    onClicked: {
                        const win = sidebar.Window.window
                        if (win && win.openTagDialog)
                            win.openTagDialog()
                    }
                }
            }
            CollapsibleBody {
                open: typeof tagStore !== "undefined" && !!tagStore && sidebar.defaultVisible("tags") && !sidebar.sectionHidden("tags")
                Repeater {
                    model: typeof tagStore !== "undefined" && tagStore && sidebar.defaultVisible("tags") ? tagStore.tags : []
                    PlaceRow {
                        id: tagSideRow
                        required property var modelData
                        text: modelData.name
                        glyph: ""
                        dotColor: sidebar.tagColor(tagSideRow.modelData.color)
                        onClicked: sidebar.openTagFilter(modelData)
                        // Drag-to-tag: dropping local files onto a tag assigns it without moving originals (Phase 10.6).
                        DropArea {
                            anchors.fill: parent
                            keys: ["text/uri-list"]
                            onDropped: (drop) => {
                                if (typeof tagStore !== "undefined" && tagStore && drop.hasUrls) {
                                    const paths = sidebar.targetFileOps ? sidebar.targetFileOps.localPaths(drop.urls) : []
                                    if (paths.length > 0)
                                        tagStore.assign(paths, tagSideRow.modelData.id)
                                    drop.accept(Qt.LinkAction)
                                }
                            }
                        }
                    }
                }
            }

            // User-created custom sidebar sections (Phase 11).
            Repeater {
                model: typeof sidebarConfig !== "undefined" && sidebarConfig ? sidebarConfig.customSections.filter(s => !s.hidden) : []
                ColumnLayout {
                    id: customSec
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 1
                    SectionLabel {
                        visible: !sidebar.compact
                        glyph: "folder"
                        text: customSec.modelData.title
                        collapsed: !!customSec.modelData.collapsed
                        onToggleRequested: if (typeof sidebarConfig !== "undefined" && sidebarConfig)
                            sidebarConfig.setSectionCollapsed(customSec.modelData.id, !customSec.modelData.collapsed)
                    }
                    CollapsibleBody {
                        open: !customSec.modelData.collapsed
                        Repeater {
                            model: customSec.modelData.items
                            PlaceRow {
                                id: customItemRow
                                required property var modelData
                                text: modelData.label
                                glyph: modelData.kind === "search" ? "search" : modelData.kind === "file" ? "file" : "folder"
                                onClicked: {
                                    if (modelData.kind === "search" && sidebar.target) {
                                        sidebar.target.folder.searchScope = "home"
                                        sidebar.target.folder.query = modelData.target
                                    } else {
                                        sidebar.go(modelData.target)
                                    }
                                }
                                TapHandler {
                                    acceptedButtons: Qt.RightButton
                                    onTapped: (point) => {
                                        customBmMenu.sectionId = customSec.modelData.id
                                        customBmMenu.bm = customItemRow.modelData
                                        customBmMenu.openAt(null, point.scenePosition)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            StashMenu {
                id: customBmMenu
                property string sectionId: ""
                property var bm: null
                StashMenu {
                    title: qsTr("Move to Section")
                    Repeater {
                        model: typeof sidebarConfig !== "undefined" && sidebarConfig ? sidebarConfig.customSections : []
                        StashMenuItem {
                            required property var modelData
                            enabled: modelData.id !== customBmMenu.sectionId
                            text: modelData.title
                            onTriggered: if (customBmMenu.bm && typeof sidebarConfig !== "undefined" && sidebarConfig)
                                sidebarConfig.moveBookmark(customBmMenu.sectionId, customBmMenu.bm.id, modelData.id)
                        }
                    }
                }
                MenuLine { }
                StashMenuItem {
                    text: qsTr("Remove from Section")
                    onTriggered: if (customBmMenu.bm && typeof sidebarConfig !== "undefined" && sidebarConfig)
                        sidebarConfig.removeBookmark(customBmMenu.sectionId, customBmMenu.bm.id)
                }
            }
        }
    }
}
