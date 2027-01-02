import QtQuick
import QtQuick.Layouts

// The breadcrumb path from the left edge; its folders take dropped
// files. Back and forward sit at the right end (and remain available on
// Alt+← / Alt+→ and the mouse's thumb buttons). The buttons for how a folder
// is shown are at the foot of the sidebar, clear of a titlebar's own.
Rectangle {
    id: bar

    // Ctrl+L: the path as text to edit. Enter goes there (or connects to a
    // server's address), Escape cancels, Tab completes a folder name.
    property bool editing: false
    // The right pane of a split has a close button (Ctrl+W).
    property bool closable: false
    // Hide back/forward when a narrow pane at large text scale needs the room
    // for the path and close button; Alt+← / Alt+→ still work.
    readonly property bool showNav: width >= Math.round((closable ? 180 : 120) * theme.textScale)
    signal closeRequested()
    signal editDone()

    function editPath() {
        searchDelay.stop()
        if (backend.folder.query.length === 0 && backend.folder.narrow.length === 0)
            searchField.text = ""
        if (!editing) {
            pathField.text = backend.typedPath()
            editing = true
        }
        pathField.forceActiveFocus()
        pathField.selectAll()
    }
    function stopEditing() {
        editing = false
        editDone()
    }
    // /: search this folder and every folder below it, as you type. The
    // results replace the folder until Escape, or until going elsewhere.
    property bool searchOpen: false
    readonly property bool searching: searchOpen || backend.folder.query.length > 0 || backend.folder.narrow.length > 0 || searchFocused
    readonly property bool searchFocused: searchField.activeFocus
    // Whether the field narrows this folder to what's typed, rather than
    // searching every folder below it.
    property bool narrowing: false
    // Graphical Filter Editor popover state (Phase 10 query round-trip).
    property bool filterEditorOpen: false
    property string feExt: ""
    property string feType: ""
    property string feSize: ""
    property string feModified: ""
    property string feTag: ""
    property string feContent: ""
    function loadFilterEditor() {
        feExt = ""; feType = ""; feSize = ""; feModified = ""; feTag = ""; feContent = ""
        const raw = searchField.text.trim()
        const toks = raw.match(/(?:[^\s"]+|"[^"]*")+/g) || []
        for (const t of toks) {
            const idx = t.indexOf(":")
            if (idx <= 0) continue
            const k = t.slice(0, idx).toLowerCase()
            const v = t.slice(idx + 1).replace(/^"|"$/g, "")
            if (k === "ext") feExt = v
            else if (k === "type") feType = v
            else if (k === "size") feSize = v
            else if (k === "modified") feModified = v
            else if (k === "tag") feTag = v
            else if (k === "content") feContent = v
        }
    }
    function applyFilterEditor() {
        const raw = searchField.text.trim()
        const toks = (raw.match(/(?:[^\s"]+|"[^"]*")+/g) || []).filter(t => {
            const idx = t.indexOf(":")
            if (idx <= 0) return true
            const k = t.slice(0, idx).toLowerCase()
            return ["ext", "type", "size", "modified", "tag", "content"].indexOf(k) < 0
        })
        const quote = (v) => v.indexOf(" ") >= 0 ? "\"" + v + "\"" : v
        if (feExt.trim()) toks.push("ext:" + feExt.trim())
        if (feType.trim()) toks.push("type:" + feType.trim())
        if (feSize.trim()) toks.push("size:" + feSize.trim())
        if (feModified.trim()) toks.push("modified:" + feModified.trim())
        if (feTag.trim()) toks.push("tag:" + quote(feTag.trim()))
        if (feContent.trim()) toks.push("content:" + quote(feContent.trim()))
        const combined = toks.join(" ")
        narrowing = false
        searchField.text = combined
        backend.folder.query = combined
        filterEditorOpen = false
        searchField.forceActiveFocus()
    }
    function search() {
        // Flip searchOpen before focusing so the clipping search area is
        // visible and enabled when forceActiveFocus() runs.
        bar.searchOpen = true
        // What narrowed this folder becomes the search, looking deeper.
        const narrowed = backend.folder.narrow
        narrowing = false
        if (narrowed.length > 0) {
            const q = narrowed.trim()
            if (q.length > 0) {
                searchField.text = narrowed
                backend.folder.query = q
                searchField.forceActiveFocus()
                searchField.cursorPosition = searchField.text.length
                return
            }
            backend.folder.narrow = ""
            searchField.text = ""
        }
        searchField.forceActiveFocus()
        searchField.selectAll()
    }
    // Letters and digits typed over the folder narrow it to the items whose
    // names contain them, from the first key, and the typing goes on in the
    // field. With a search up, they go on its query instead.
    function narrowBy(text) {
        bar.searchOpen = true
        if (backend.folder.query.length > 0 || searchDelay.running) {
            searchField.text += text
            searchDelay.restart()
        } else {
            narrowing = true
            searchField.text = backend.folder.narrow + text
            backend.folder.narrow = searchField.text
        }
        searchField.forceActiveFocus()
        searchField.cursorPosition = searchField.text.length
    }
    function endSearch() {
        searchDelay.stop()
        searchField.text = ""
        backend.folder.query = ""
        backend.folder.narrow = ""
        narrowing = false
        filterEditorOpen = false
        bar.searchOpen = false
        editDone()
    }
    Timer {
        id: searchDelay
        interval: 150
        onTriggered: backend.folder.query = searchField.text.trim()
    }
    // Going to another folder ends the search there.
    Connections {
        target: backend.folder
        function onQueryChanged() { if (backend.folder.query === "" && backend.folder.narrow === "" && !searchField.activeFocus) searchField.text = "" }
        function onNarrowChanged() {
            if (backend.folder.narrow === "" && !searchField.activeFocus) {
                bar.narrowing = false
                if (backend.folder.query === "")
                    searchField.text = ""
            }
        }
        // Going to another folder while typing (Alt+← and Alt+→ work from
        // the field) ends the filter or a pending search there too: what was
        // typed was for the folder left, and the keyboard goes back to the files.
        function onPathChanged() {
            const pendingSearch = searchDelay.running
            searchDelay.stop()
            if (!bar.narrowing && !pendingSearch && !searchField.activeFocus && !bar.searchOpen)
                return
            bar.narrowing = false
            bar.filterEditorOpen = false
            bar.searchOpen = false
            searchField.text = ""
            if (searchField.activeFocus)
                bar.editDone()
        }
    }

    // Transparent: the window draws one bar across the whole top, so the
    // path bars of one or two panes read as part of it.
    color: "transparent"
    property int sidebarWidth: 0
    readonly property int barHeight: Math.round(60 * theme.textScale)
    property int tabStripHeight: 0
    readonly property bool hasSearchWarnings: backend.folder.query.length > 0 && backend.folder.searchWarnings.length > 0
    readonly property bool showPartialBanner: backend.folder.query.length > 0 && (backend.folder.searchTruncated || backend.folder.searchInaccessibleCount > 0 || backend.folder.searchSkippedCount > 0)
    readonly property int searchAnimDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    readonly property int searchAreaTargetHeight: Math.ceil(searchAreaContent.implicitHeight) + 12
    property real animatedSearchHeight: bar.searching ? bar.searchAreaTargetHeight : 0
    Behavior on animatedSearchHeight { NumberAnimation { duration: bar.searchAnimDuration; easing.type: Easing.OutCubic } }
    readonly property bool searchVisible: bar.searching || animatedSearchHeight > 0.5
    implicitHeight: barHeight + tabStripHeight + Math.round(animatedSearchHeight)

    // Slide the search drawer out strictly over the content area (never over
    // the sidebar), anchored to its bottom edge so it glides down behind the
    // top bar the same way statusBanner and the other drawers do.
    Rectangle {
        id: searchClip
        objectName: "searchArea"
        y: bar.barHeight + bar.tabStripHeight
        anchors.left: parent.left
        anchors.leftMargin: bar.sidebarWidth
        anchors.right: parent.right
        height: Math.round(bar.animatedSearchHeight)
        visible: bar.searchVisible
        clip: true
        color: theme.background

        ColumnLayout {
            id: searchAreaContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.bottomMargin: 6
            spacing: 6

            RowLayout {
                id: searchRow
                enabled: bar.searching
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(searchField.implicitHeight, Math.round(38 * theme.textScale))
                spacing: 4
                PlainField {
                    id: searchField
                    Layout.fillWidth: true
                    objectName: "searchField"
                    placeholderText: qsTr("Search")
                    Layout.minimumWidth: 0
                    font.pixelSize: Math.round(14 * theme.textScale)
                    // Room at the end for where it searches; padding isn't mirrored.
                    readonly property int scopeRoom: scope.visible ? Math.ceil(scope.width) + 24 : 12
                    leftPadding: LayoutMirroring.enabled ? scopeRoom + searchingSpinner.room : 12
                    rightPadding: LayoutMirroring.enabled ? 12 : scopeRoom + searchingSpinner.room
                    // Turning while the search goes through the folders, beside
                    // where it searches.
                    Spinner {
                        id: searchingSpinner
                        readonly property int room: visible ? width + 10 : 0
                        visible: backend.folder.loading && backend.folder.query.length > 0
                        anchors.right: scope.visible ? scope.left : parent.right
                        anchors.rightMargin: scope.visible ? 10 : 12
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    // Where it searches, at the end of the field. Unlike a
                    // placeholder, it stays while typing. Plugins' views have
                    // nothing below them.
                    StashText {
                        id: scope
                        readonly property string here: backend.crumbs.length > 0 ? backend.crumbs[backend.crumbs.length - 1].name : ""
                        // Reserve at least half the field for the typed query, eliding
                        // or hiding the scope label in narrow split panes at large text scales.
                        readonly property real maxRoom: Math.max(0, Math.floor(searchField.width * 0.5) - 24 - searchingSpinner.room)
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, maxRoom)
                        visible: width >= 40
                        elide: Text.ElideRight
                        // Narrowing, like a plugin's view, looks no deeper than here.
                        text: bar.narrowing || backend.path.startsWith("plugin:") || backend.folder.searchScope === "here"
                              ? qsTr("Search %1").arg(here)
                              : backend.folder.searchScope === "home" ? qsTr("Search Home")
                              : qsTr("Search %1 and below").arg(here)
                        color: scopeHover.hovered ? theme.accent : theme.secondaryForeground
                        size: 12
                        readonly property bool switchable: backend.path !== "recent:" && !backend.path.startsWith("plugin:")
                        HoverHandler { id: scopeHover; enabled: scope.switchable; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            enabled: scope.switchable
                            onTapped: {
                                // Preserve typed query while cycling scope: below -> here -> home -> below.
                                if (bar.narrowing) {
                                    backend.folder.searchScope = "below"
                                    bar.search()
                                } else if (backend.folder.searchScope === "below") {
                                    backend.folder.searchScope = "here"
                                } else if (backend.folder.searchScope === "here") {
                                    backend.folder.searchScope = "home"
                                } else {
                                    backend.folder.searchScope = "below"
                                }
                            }
                        }
                    }
                    // Narrowing needs nothing read, so it follows every key at once.
                    onTextEdited: {
                        if (bar.narrowing)
                            backend.folder.narrow = text
                        else
                            searchDelay.restart()
                    }
                    onActiveFocusChanged: {
                        if (!activeFocus) {
                            if (backend.folder.narrow === "")
                                bar.narrowing = false
                            if (backend.folder.query === "" && backend.folder.narrow === "" && !bar.filterEditorOpen)
                                bar.searchOpen = false
                        }
                    }
                    // No name holds a /, so typing one while narrowing searches
                    // every folder below for what's typed, as / does over the folder.
                    Keys.onPressed: (event) => {
                        if (bar.narrowing && event.text === "/") {
                            if (backend.path !== "recent:")
                                bar.search()
                            event.accepted = true
                        }
                    }
                    // Narrowing, Enter opens the first match, as it would from the
                    // folder: into a folder (which ends the narrowing), or a file in
                    // its app. ↓ goes to the matches instead, to pick another.
                    function openFirst() {
                        if (backend.folder.narrow.trim().length === 0) {
                            bar.endSearch()
                            return
                        }
                        const first = backend.folder.count > 0 ? backend.folder.get(0).path : ""
                        if (!first)
                            return
                        bar.editDone()
                        backend.open(first)
                    }
                    // Enter or ↓ goes to the results, leaving the search up.
                    function toResults() {
                        searchDelay.stop()
                        if (bar.narrowing) {
                            if (backend.folder.narrow.trim().length === 0)
                                bar.endSearch()
                            else
                                bar.editDone()
                            return
                        }
                        backend.folder.query = text.trim()
                        if (backend.folder.query === "")
                            bar.endSearch()
                        else
                            bar.editDone()
                    }
                    onAccepted: bar.narrowing ? openFirst() : toResults()
                    Keys.onDownPressed: toResults()
                    Keys.onEscapePressed: bar.endSearch()
                }

                IconButton {
                    glyph: "filter"
                    active: bar.filterEditorOpen
                    text: qsTr("Search filters")
                    onClicked: {
                        if (!bar.filterEditorOpen)
                            bar.loadFilterEditor()
                        bar.filterEditorOpen = !bar.filterEditorOpen
                    }
                }
                IconButton {
                    glyph: "close"
                    text: qsTr("Close search")
                    onClicked: bar.endSearch()
                }
            }

            // Graphical Filter Editor round-tripping with the query field (Phase 10).
            Rectangle {
                id: filterEditorCard
                objectName: "searchFilterEditor"
                visible: bar.filterEditorOpen && bar.searching
                Layout.fillWidth: true
                implicitHeight: feGrid.implicitHeight + 16
                radius: Math.min(6, theme.radius)
                color: theme.lighterBackground
                border.width: 1
                border.color: Qt.alpha(theme.foreground, 0.16)
                GridLayout {
                    id: feGrid
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    columns: 4
                    columnSpacing: 8
                    rowSpacing: 6
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Extensions") }
                    PlainField { Layout.fillWidth: true; placeholderText: "jpg,png"; text: bar.feExt; onTextEdited: bar.feExt = text }
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Type") }
                    PlainField { Layout.fillWidth: true; placeholderText: "image,video,pdf"; text: bar.feType; onTextEdited: bar.feType = text }
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Size") }
                    PlainField { Layout.fillWidth: true; placeholderText: ">5MB or <=512MiB"; text: bar.feSize; onTextEdited: bar.feSize = text }
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Modified") }
                    PlainField { Layout.fillWidth: true; placeholderText: "today, last-week"; text: bar.feModified; onTextEdited: bar.feModified = text }
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Tag") }
                    PlainField { Layout.fillWidth: true; placeholderText: qsTr("Tag name"); text: bar.feTag; onTextEdited: bar.feTag = text }
                    StashText { size: 11; color: theme.secondaryForeground; text: qsTr("Contains") }
                    PlainField { Layout.fillWidth: true; placeholderText: qsTr("Plain text"); text: bar.feContent; onTextEdited: bar.feContent = text }
                    Item { Layout.columnSpan: 2 }
                    PlainButton { text: qsTr("Clear"); onClicked: { bar.feExt = ""; bar.feType = ""; bar.feSize = ""; bar.feModified = ""; bar.feTag = ""; bar.feContent = "" } }
                    PlainButton { text: qsTr("Apply Filters"); primary: true; onClicked: bar.applyFilterEditor() }
                }
            }

            // Inline query correction hints for malformed recognized filters (Phase 10).
            Rectangle {
                id: warningsRow
                objectName: "searchWarningsBanner"
                visible: bar.hasSearchWarnings
                Layout.fillWidth: true
                implicitHeight: warnText.implicitHeight + 10
                radius: Math.min(4, theme.radius)
                color: Qt.alpha(theme.yellow, 0.14)
                StashText {
                    id: warnText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    wrapMode: Text.Wrap
                    size: 12
                    color: theme.yellow
                    text: backend.folder.searchWarnings.join(" · ")
                }
            }

            // Explicit partial-results & skipped/inaccessible indicator (Phase 10.3/10.5).
            Rectangle {
                id: partialRow
                objectName: "searchPartialBanner"
                visible: bar.showPartialBanner
                Layout.fillWidth: true
                implicitHeight: Math.max(Math.round(32 * theme.textScale), partialLayout.implicitHeight + 8)
                radius: Math.min(4, theme.radius)
                color: Qt.alpha(theme.accent, 0.12)
                RowLayout {
                    id: partialLayout
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8
                    StashText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        size: 12
                        color: theme.foreground
                        text: {
                            const parts = []
                            if (backend.folder.searchTruncated)
                                parts.push(qsTr("Partial results — showing first %1 matches").arg(backend.folder.searchLimit))
                            else
                                parts.push(qsTr("%1 matches").arg(backend.folder.count))
                            if (backend.folder.searchInaccessibleCount > 0)
                                parts.push(qsTr("%1 unreadable folders skipped").arg(backend.folder.searchInaccessibleCount))
                            if (backend.folder.searchSkippedCount > 0)
                                parts.push(qsTr("%1 oversized files skipped").arg(backend.folder.searchSkippedCount))
                            return parts.join(" · ")
                        }
                    }
                    PlainButton {
                        visible: backend.folder.searchTruncated
                        text: qsTr("Continue")
                        onClicked: backend.folder.continueSearch()
                    }
                    PlainButton {
                        text: qsTr("Refine")
                        onClicked: {
                            searchField.forceActiveFocus()
                            searchField.cursorPosition = searchField.text.length
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        height: bar.barHeight
        anchors.leftMargin: 26
        anchors.rightMargin: 14
        spacing: 4

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumWidth: 0

            PlainField {
                id: pathField
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: bar.editing || opacity > 0.01
                enabled: bar.editing
                opacity: bar.editing ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: bar.searchAnimDuration; easing.type: Easing.OutCubic } }
                font.pixelSize: Math.round(14 * theme.textScale)
                placeholderText: qsTr("A folder, smb://host/share or sftp://host/")
                onAccepted: {
                    if (backend.goTyped(text))
                        bar.stopEditing()
                }
                Keys.onEscapePressed: bar.stopEditing()
                Keys.onTabPressed: {
                    text = backend.completePath(text)
                    cursorPosition = text.length
                }
                onActiveFocusChanged: if (!activeFocus && bar.editing) bar.stopEditing()
            }

            Flickable {
                anchors.fill: parent
                // 4 px of bleed on each side keeps the first and last crumbs'
                // drop highlight inside the clip without shifting resting text.
                anchors.leftMargin: -4
                anchors.rightMargin: -4
                visible: !bar.editing || opacity > 0.01
                enabled: !bar.editing
                opacity: bar.editing ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: bar.searchAnimDuration; easing.type: Easing.OutCubic } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onClicked: bar.editPath()
                }
                contentWidth: Math.max(width, crumbs.implicitWidth + 8)
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                // Long paths keep their end in view; that's where you are.
                // Mirrored, the end is on the left.
                function revealEnd() { contentX = LayoutMirroring.enabled ? 0 : Math.max(0, contentWidth - width) }
                onContentWidthChanged: revealEnd()
                onWidthChanged: revealEnd()
                LayoutMirroring.onEnabledChanged: revealEnd()

                Row {
                    id: crumbs
                    // A Row isn't placed by its Flickable, so it's moved to the
                    // right edge by hand when mirrored.
                    x: LayoutMirroring.enabled ? parent.width - width - 4 : 4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Repeater {
                        model: backend.crumbs
                        Row {
                            id: crumb
                            required property var modelData
                            required property int index
                            readonly property bool last: index === backend.crumbs.length - 1
                            spacing: 10
                            StashText {
                                // No separator after / itself: "/ run", not "/ / run".
                                visible: crumb.index > 0 && !(crumb.index === 1 && backend.crumbs[0].name === "/")
                                text: "/"
                                color: Qt.alpha(theme.foreground, 0.35)
                                size: 14
                            }
                            StashText {
                                text: crumb.modelData.name
                                color: crumb.last || crumbDrop.lit ? theme.brightForeground : crumbMouse.containsMouse ? theme.foreground : theme.secondaryForeground
                                size: 14
                                font.weight: crumb.last ? Font.DemiBold : Font.Normal
                                // Files dropped on a folder up the path land in
                                // it, the way to take something out of the
                                // folder it's in; it lights up to say it would
                                // take them. Not the folder shown, which the
                                // view below drops into.
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    z: -1
                                    visible: crumbDrop.lit
                                    radius: Math.min(4, theme.radius)
                                    color: Qt.alpha(theme.accent, 0.16)
                                    border.width: 1
                                    border.color: theme.accent
                                }
                                ItemDrop {
                                    id: crumbDrop
                                    objectName: "crumbDrop"
                                    anchors.margins: -4
                                    folder: crumb.last ? "" : crumb.modelData.path
                                    springs: false
                                }
                                MouseArea {
                                    id: crumbMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    // The folder you're in opens the path for typing, as Ctrl+L does.
                                    cursorShape: crumb.last ? Qt.IBeamCursor : Qt.PointingHandCursor
                                    onClicked: crumb.last ? bar.editPath() : backend.navigate(crumb.modelData.path)
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            visible: bar.showNav
            implicitWidth: 6
        }
        // Mirrored, back points right.
        Row {
            visible: bar.showNav
            spacing: 0
            // Optional Git repo/branch pill (Phase 15.1 — hidden when disabled or not in a repo).
            Rectangle {
                visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.enabled
                         && gitProvider.currentRepoRoot.length > 0 && bar.width >= Math.round(320 * theme.textScale)
                anchors.verticalCenter: parent.verticalCenter
                height: Math.round(24 * theme.textScale)
                width: Math.min(Math.round(140 * theme.textScale), gitPillText.implicitWidth + 14)
                radius: Math.min(theme.radius, 6)
                color: Qt.alpha(theme.accent, 0.14)
                border.width: 1
                border.color: Qt.alpha(theme.accent, 0.4)
                StashText {
                    id: gitPillText
                    anchors.centerIn: parent
                    width: parent.width - 10
                    horizontalAlignment: Text.AlignHCenter
                    size: 11
                    elide: Text.ElideRight
                    color: theme.accent
                    text: (typeof gitProvider !== "undefined" && gitProvider && gitProvider.currentBranch ? gitProvider.currentBranch : "git")
                        + (typeof gitProvider !== "undefined" && gitProvider && gitProvider.currentWorktree ? " *" : "")
                }
                TapHandler {
                    onTapped: {
                        const w = bar.Window.window
                        if (w && w.openGit) w.openGit(backend.path, "")
                    }
                }
            }
            IconButton {
                visible: bar.width >= Math.round((bar.closable ? 220 : 160) * theme.textScale)
                glyph: "search"
                text: qsTr("Search")
                active: bar.searching
                onClicked: {
                    if (bar.editing) bar.stopEditing()
                    if (bar.searching) bar.endSearch()
                    else if (backend.path === "recent:") bar.narrowBy("")
                    else bar.search()
                }
            }
            IconButton {
                objectName: "backButton"
                implicitWidth: Math.round(34 * theme.textScale)
                glyph: LayoutMirroring.enabled ? "forward" : "back"
                text: qsTr("Back")
                enabled: backend.canBack
                onClicked: {
                    bar.stopEditing()
                    backend.back()
                }
            }
            IconButton {
                objectName: "forwardButton"
                implicitWidth: Math.round(34 * theme.textScale)
                glyph: LayoutMirroring.enabled ? "back" : "forward"
                text: qsTr("Forward")
                enabled: backend.canForward
                onClicked: {
                    bar.stopEditing()
                    backend.forward()
                }
            }
        }

        Item {
            visible: bar.closable
            implicitWidth: 14
        }
        IconButton {
            objectName: "closePaneButton"
            visible: bar.closable
            glyph: "close"
            text: qsTr("Close this pane")
            onClicked: bar.closeRequested()
        }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.leftMargin: bar.sidebarWidth
        anchors.right: parent.right
        height: 1
        color: Qt.alpha(theme.foreground, 0.12)
        visible: bar.sidebarWidth === 0 || bar.tabStripHeight > 0 || bar.animatedSearchHeight > 0.5
    }
}
