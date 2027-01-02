import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Stash 1.0

// Searchable Preferences window (Phase 9.2, 9.4, 9.5) exposing only backed
// settings with per-setting & category reset, live reversible updates across
// all windows, explicit Apply for profile changes and destructive clears,
// keymap conflict diagnostics, and context-menu customization.
StashDialog {
    id: prefs

    property var host: ApplicationWindow.window
    property string category: "general"
    property string filterText: ""
    property string pendingProfile: ""
    property var profileDiff: []
    property string statusNotice: ""
    property string editingActionId: ""
    property string bindingDraft: ""
    property var conflictsList: []
    property var menuItems: []

    readonly property var categories: [
        { id: "general", label: qsTr("General & Navigation") },
        { id: "views", label: qsTr("Appearance & Views") },
        { id: "sidebar", label: qsTr("Sidebar & Chrome") },
        { id: "shelf", label: qsTr("Shelf") },
        { id: "keyboard", label: qsTr("Keyboard & Actions") },
        { id: "menus", label: qsTr("Context Menus") },
        { id: "advanced", label: qsTr("Advanced") }
    ]
    property string newSectionName: ""

    title: qsTr("Preferences")
    cardWidth: 780
    onScrimClicked: close()

    function openPrefs(initialCategory) {
        if (initialCategory)
            category = initialCategory
        filterText = ""
        pendingProfile = ""
        profileDiff = []
        statusNotice = ""
        editingActionId = ""
        bindingDraft = ""
        refreshRegistryState()
        up = true
        searchField.forceActiveFocus()
    }

    function refreshRegistryState() {
        if (typeof actionRegistry === "undefined" || !actionRegistry)
            return
        conflictsList = actionRegistry.conflicts()
        menuItems = actionRegistry.menuLayout()
    }

    function close() {
        up = false
        pendingProfile = ""
        profileDiff = []
        editingActionId = ""
        if (host && host.activePane)
            host.activePane.focusView()
    }

    function matches(label) {
        const q = filterText.trim().toLowerCase()
        return q.length === 0 || label.toLowerCase().includes(q)
    }

    function setPref(key, value) {
        if (!host)
            return
        host[key] = value
        windows.broadcastPreference(key, value)
    }

    function resetCategory() {
        if (category === "general") {
            setPref("startupMode", "home")
            setPref("startupFolder", "")
            setPref("hoverPeek", false)
            statusNotice = qsTr("Reset General & Navigation settings.")
        } else if (category === "views") {
            setPref("viewMode", "columns")
            setPref("zoom", 1.0)
            setPref("density", "standard")
            setPref("distractionFree", false)
            setPref("showPathBar", true)
            setPref("showStatusBar", true)
            setPref("showSizeCol", true)
            setPref("showDateCol", true)
            setPref("listColOrder", "size-date")
            setPref("thumbBg", "transparent")
            setPref("sidebarSize", 190)
            setPref("splitOrientation", "horizontal")
            setPref("splitRatioHorizontal", 0.5)
            setPref("splitRatioVertical", 0.5)
            setPref("columnRatios", ({}))
            statusNotice = qsTr("Reset Appearance & Views settings.")
        } else if (category === "sidebar") {
            setPref("compactSidebar", false)
            if (typeof sidebarConfig !== "undefined" && sidebarConfig)
                sidebarConfig.restoreAllDefaults()
            statusNotice = qsTr("Reset Sidebar settings.")
        } else if (category === "keyboard" && typeof actionRegistry !== "undefined" && actionRegistry) {
            actionRegistry.resetKeymap()
            pendingProfile = ""
            profileDiff = []
            refreshRegistryState()
            statusNotice = qsTr("Reset keyboard shortcuts to Anarchy default.")
        } else if (category === "menus" && typeof actionRegistry !== "undefined" && actionRegistry) {
            actionRegistry.resetMenuLayout()
            refreshRegistryState()
            statusNotice = qsTr("Reset context menu arrangement.")
        }
    }

    Connections {
        target: typeof actionRegistry !== "undefined" ? actionRegistry : null
        function onKeymapChanged() { prefs.refreshRegistryState() }
        function onMenuChanged() { prefs.refreshRegistryState() }
    }

    Keys.onEscapePressed: prefs.close()

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        PlainField {
            id: searchField
            Layout.fillWidth: true
            placeholderText: qsTr("Search preferences and shortcuts…")
            text: prefs.filterText
            onTextEdited: prefs.filterText = text
        }
        PlainButton {
            visible: prefs.category !== "shelf" && prefs.category !== "advanced"
            text: qsTr("Reset Category")
            onClicked: prefs.resetCategory()
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(380 * theme.textScale)
        spacing: 12

        // Category rail
        ColumnLayout {
            Layout.fillWidth: false
            Layout.minimumWidth: Math.round(180 * theme.textScale)
            Layout.preferredWidth: Math.round(190 * theme.textScale)
            Layout.maximumWidth: Math.round(200 * theme.textScale)
            Layout.fillHeight: true
            spacing: 2
            Repeater {
                model: prefs.categories
                Rectangle {
                    id: catItem
                    required property var modelData
                    Layout.fillWidth: true
                    height: Math.round(32 * theme.textScale)
                    radius: Math.min(4, theme.radius)
                    color: prefs.category === modelData.id ? Qt.alpha(theme.accent, 0.16)
                         : catHover.hovered && InputMode.pointer ? Qt.alpha(theme.foreground, 0.06)
                         : "transparent"
                    HoverHandler { id: catHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: prefs.category = catItem.modelData.id }
                    StashText {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        elide: Text.ElideRight
                        color: prefs.category === catItem.modelData.id ? theme.brightForeground : theme.foreground
                        font.weight: prefs.category === catItem.modelData.id ? Font.DemiBold : Font.Normal
                        text: catItem.modelData.label
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: Qt.alpha(theme.foreground, 0.12) }

        // Content pane
        Flickable {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: contentCol.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StashScrollBar { }

            ColumnLayout {
                id: contentCol
                width: parent.width - 10
                spacing: 10

                // ── General & Navigation ──
                ColumnLayout {
                    visible: prefs.category === "general"
                    Layout.fillWidth: true
                    spacing: 10
                    RowLayout {
                        visible: prefs.matches("startup mode home folder restore session")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Startup mode"); color: theme.foreground }
                        ComboBox {
                            id: startupCombo
                            Layout.preferredWidth: Math.round(220 * theme.textScale)
                            model: [
                                { id: "home", label: qsTr("Home folder") },
                                { id: "folder", label: qsTr("Chosen folder") },
                                { id: "restore", label: qsTr("Restore last session") }
                            ]
                            textRole: "label"
                            valueRole: "id"
                            currentIndex: prefs.host ? Math.max(0, ["home", "folder", "restore"].indexOf(prefs.host.startupMode)) : 0
                            onActivated: prefs.setPref("startupMode", currentValue)
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("startup folder path") && !!prefs.host && prefs.host.startupMode === "folder"
                        Layout.fillWidth: true
                        StashText { text: qsTr("Startup folder"); color: theme.foreground }
                        PlainField {
                            Layout.fillWidth: true
                            text: prefs.host ? prefs.host.startupFolder : ""
                            placeholderText: qsTr("/path/to/folder")
                            onAccepted: prefs.setPref("startupFolder", text)
                        }
                    }
                    StashCheckBox {
                        visible: prefs.matches("hover peek preview")
                        text: qsTr("Enable hover peek in columns")
                        checked: !!prefs.host && prefs.host.hoverPeek
                        onToggled: prefs.setPref("hoverPeek", checked)
                    }
                    StashCheckBox {
                        visible: prefs.matches("git status indicators branch diff developer") && typeof gitProvider !== "undefined" && !!gitProvider
                        text: qsTr("Enable Git status indicators (optional, async)")
                        checked: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.enabled
                        onToggled: if (typeof gitProvider !== "undefined" && gitProvider) gitProvider.enabled = checked
                    }
                    StashCheckBox {
                        visible: prefs.matches("terminal drawer embedded shell pty developer") && typeof terminalSession !== "undefined" && !!terminalSession
                        text: qsTr("Enable embedded terminal drawer")
                        checked: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.enabled
                        onToggled: if (typeof terminalSession !== "undefined" && terminalSession) terminalSession.enabled = checked
                    }
                    RowLayout {
                        visible: prefs.matches("plugins extensions providers integrations localsend") && !!prefs.host && !!prefs.host.openPluginManager
                        Layout.fillWidth: true
                        spacing: 12
                        StashText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.Wrap
                            color: theme.secondaryForeground
                            size: 12
                            text: qsTr("Manage installed plugins, permissions, and external providers.")
                        }
                        PlainButton {
                            text: qsTr("Plugins & Integrations…")
                            onClicked: {
                                prefs.close()
                                prefs.host.openPluginManager()
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Qt.alpha(theme.foreground, 0.12)
                    }
                    RowLayout {
                        visible: prefs.matches("clear session data reset")
                        Layout.fillWidth: true
                        spacing: 12
                        StashText {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            wrapMode: Text.Wrap
                            color: theme.secondaryForeground
                            size: 12
                            text: qsTr("Remove saved local tab & split session snapshot.")
                        }
                        PlainButton {
                            text: qsTr("Clear Session Data")
                            onClicked: {
                                windows.clearSessionData()
                                prefs.statusNotice = qsTr("Saved session data cleared.")
                            }
                        }
                    }
                }

                // ── Appearance & Views ──
                ColumnLayout {
                    visible: prefs.category === "views"
                    Layout.fillWidth: true
                    spacing: 10
                    RowLayout {
                        visible: prefs.matches("default view columns list grid")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Default view mode"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("Columns")
                            primary: !!prefs.host && prefs.host.viewMode === "columns"
                            onClicked: prefs.setPref("viewMode", "columns")
                        }
                        PlainButton {
                            text: qsTr("List")
                            primary: !!prefs.host && prefs.host.viewMode === "list"
                            onClicked: prefs.setPref("viewMode", "list")
                        }
                        PlainButton {
                            text: qsTr("Grid")
                            primary: !!prefs.host && prefs.host.viewMode === "grid"
                            onClicked: prefs.setPref("viewMode", "grid")
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("zoom size scale")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Default zoom"); color: theme.foreground }
                        StashText {
                            text: prefs.host ? Math.round(prefs.host.zoom * 100) + "%" : "100%"
                            color: theme.secondaryForeground
                        }
                        PlainButton { text: "−"; onClicked: if (prefs.host) prefs.setPref("zoom", Math.max(0.75, prefs.host.zoom - 0.25)) }
                        PlainButton { text: "100%"; onClicked: prefs.setPref("zoom", 1.0) }
                        PlainButton { text: "+"; onClicked: if (prefs.host) prefs.setPref("zoom", Math.min(2.0, prefs.host.zoom + 0.25)) }
                    }
                    RowLayout {
                        visible: prefs.matches("split orientation stacked side by side")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Split orientation"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("Side by side")
                            primary: !!prefs.host && prefs.host.splitOrientation === "horizontal"
                            onClicked: prefs.setPref("splitOrientation", "horizontal")
                        }
                        PlainButton {
                            text: qsTr("Stacked")
                            primary: !!prefs.host && prefs.host.splitOrientation === "vertical"
                            onClicked: prefs.setPref("splitOrientation", "vertical")
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("reset column divider proportions")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Remembered column widths"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("Reset Columns")
                            onClicked: {
                                prefs.setPref("columnRatios", ({}))
                                prefs.statusNotice = qsTr("Column proportions reset.")
                            }
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("density compact standard comfortable spacing rows")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Row density"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("Compact")
                            primary: !!prefs.host && prefs.host.density === "compact"
                            onClicked: prefs.setPref("density", "compact")
                        }
                        PlainButton {
                            text: qsTr("Standard")
                            primary: !prefs.host || prefs.host.density === "standard"
                            onClicked: prefs.setPref("density", "standard")
                        }
                        PlainButton {
                            text: qsTr("Comfortable")
                            primary: !!prefs.host && prefs.host.density === "comfortable"
                            onClicked: prefs.setPref("density", "comfortable")
                        }
                    }
                    StashCheckBox {
                        visible: prefs.matches("distraction free hide sidebar chrome")
                        text: qsTr("Distraction-free mode (hide sidebar, Ctrl+Shift+F)")
                        checked: !!prefs.host && prefs.host.distractionFree
                        onToggled: prefs.setPref("distractionFree", checked)
                    }
                    StashCheckBox {
                        visible: prefs.matches("path bar toolbar show hide chrome")
                        text: qsTr("Show path bar")
                        checked: !prefs.host || prefs.host.showPathBar !== false
                        onToggled: prefs.setPref("showPathBar", checked)
                    }
                    StashCheckBox {
                        visible: prefs.matches("status bar selection bar show hide")
                        text: qsTr("Show status bar")
                        checked: !prefs.host || prefs.host.showStatusBar !== false
                        onToggled: prefs.setPref("showStatusBar", checked)
                    }
                    RowLayout {
                        visible: prefs.matches("list columns size date order visibility")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("List columns"); color: theme.foreground }
                        StashCheckBox {
                            text: qsTr("Size")
                            checked: !prefs.host || prefs.host.showSizeCol !== false
                            onToggled: prefs.setPref("showSizeCol", checked)
                        }
                        StashCheckBox {
                            text: qsTr("Date")
                            checked: !prefs.host || prefs.host.showDateCol !== false
                            onToggled: prefs.setPref("showDateCol", checked)
                        }
                        PlainButton {
                            text: prefs.host && prefs.host.listColOrder === "date-size" ? qsTr("Date · Size") : qsTr("Size · Date")
                            onClicked: prefs.setPref("listColOrder", prefs.host && prefs.host.listColOrder === "date-size" ? "size-date" : "date-size")
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("thumbnail background transparency checker surface")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Thumbnail background"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("None")
                            primary: !prefs.host || prefs.host.thumbBg === "transparent"
                            onClicked: prefs.setPref("thumbBg", "transparent")
                        }
                        PlainButton {
                            text: qsTr("Surface")
                            primary: !!prefs.host && prefs.host.thumbBg === "surface"
                            onClicked: prefs.setPref("thumbBg", "surface")
                        }
                        PlainButton {
                            text: qsTr("Checker")
                            primary: !!prefs.host && prefs.host.thumbBg === "checker"
                            onClicked: prefs.setPref("thumbBg", "checker")
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("per folder view overrides reset")
                        Layout.fillWidth: true
                        StashText { Layout.fillWidth: true; text: qsTr("Per-folder view overrides"); color: theme.foreground }
                        PlainButton {
                            text: qsTr("Reset Folder Views")
                            onClicked: {
                                if (typeof sidebarConfig !== "undefined" && sidebarConfig)
                                    sidebarConfig.resetAllFolderViews()
                                prefs.statusNotice = qsTr("All per-folder view overrides cleared.")
                            }
                        }
                    }
                }

                // ── Sidebar & Chrome (Phase 11) ──
                ColumnLayout {
                    visible: prefs.category === "sidebar"
                    Layout.fillWidth: true
                    spacing: 8
                    StashCheckBox {
                        text: qsTr("Icon-only compact sidebar")
                        checked: !!prefs.host && prefs.host.compactSidebar
                        onToggled: prefs.setPref("compactSidebar", checked)
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(theme.foreground, 0.12) }
                    StashText { text: qsTr("Default sections"); size: 12; color: theme.secondaryForeground }
                    Repeater {
                        model: [
                            { id: "home", label: qsTr("Home") },
                            { id: "pinned", label: qsTr("Pinned") },
                            { id: "views", label: qsTr("Views") },
                            { id: "devices", label: qsTr("Devices") },
                            { id: "smartFolders", label: qsTr("Smart Folders") },
                            { id: "tags", label: qsTr("Tags") }
                        ]
                        StashCheckBox {
                            required property var modelData
                            text: modelData.label
                            checked: {
                                if (typeof sidebarConfig === "undefined" || !sidebarConfig) return true
                                void sidebarConfig.revision
                                return sidebarConfig.isDefaultVisible(modelData.id)
                            }
                            onToggled: if (typeof sidebarConfig !== "undefined" && sidebarConfig)
                                sidebarConfig.setDefaultVisible(modelData.id, checked)
                        }
                    }
                    PlainButton {
                        text: qsTr("Restore All Default Sections")
                        onClicked: if (typeof sidebarConfig !== "undefined" && sidebarConfig) {
                            sidebarConfig.restoreAllDefaults()
                            prefs.statusNotice = qsTr("Restored all default sidebar sections.")
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(theme.foreground, 0.12) }
                    StashText { text: qsTr("Custom sections"); size: 12; color: theme.secondaryForeground }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        PlainField {
                            Layout.fillWidth: true
                            placeholderText: qsTr("New section name…")
                            text: prefs.newSectionName
                            onTextEdited: prefs.newSectionName = text
                        }
                        PlainButton {
                            text: qsTr("Add Section")
                            enabled: prefs.newSectionName.trim().length > 0 && typeof sidebarConfig !== "undefined" && !!sidebarConfig
                            onClicked: {
                                sidebarConfig.createSection(prefs.newSectionName.trim())
                                prefs.newSectionName = ""
                            }
                        }
                    }
                    Repeater {
                        id: customSecList
                        model: typeof sidebarConfig !== "undefined" && sidebarConfig ? sidebarConfig.customSections : []
                        RowLayout {
                            id: csRow
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 4
                            // Drag handle to reorder custom sections (Phase 11.1).
                            StashText {
                                text: "⋮⋮"
                                color: theme.secondaryForeground
                                size: 12
                                HoverHandler { cursorShape: Qt.OpenHandCursor }
                                DragHandler {
                                    target: null
                                    onActiveChanged: {
                                        if (!active) {
                                            const steps = Math.round(centroid.pressPosition.y - centroid.position.y)
                                            if (Math.abs(steps) >= 24)
                                                sidebarConfig.moveSection(csRow.modelData.id, steps > 0 ? -1 : 1)
                                        }
                                    }
                                }
                            }
                            PlainField {
                                Layout.fillWidth: true
                                text: csRow.modelData.title
                                onAccepted: {
                                    const t = text.trim()
                                    if (t.length > 0 && t !== csRow.modelData.title)
                                        sidebarConfig.renameSection(csRow.modelData.id, t)
                                }
                            }
                            IconButton {
                                glyph: "back"
                                rotation: 90
                                glyphSize: 11
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                enabled: csRow.index > 0
                                text: qsTr("Move up")
                                onClicked: sidebarConfig.moveSection(csRow.modelData.id, -1)
                            }
                            IconButton {
                                glyph: "forward"
                                rotation: 90
                                glyphSize: 11
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                enabled: csRow.index < sidebarConfig.customSections.length - 1
                                text: qsTr("Move down")
                                onClicked: sidebarConfig.moveSection(csRow.modelData.id, 1)
                            }
                            PlainButton {
                                text: csRow.modelData.hidden ? qsTr("Show") : qsTr("Hide")
                                onClicked: sidebarConfig.setSectionHidden(csRow.modelData.id, !csRow.modelData.hidden)
                            }
                            PlainButton {
                                text: qsTr("Pin & Remove")
                                visible: csRow.modelData.items && csRow.modelData.items.length > 0
                                onClicked: {
                                    const paths = sidebarConfig.removeSectionAndReturnPaths(csRow.modelData.id, true)
                                    for (const p of paths)
                                        places.pin(p)
                                    prefs.statusNotice = qsTr("Removed section and pinned %1 folder(s).").arg(paths.length)
                                }
                            }
                            PlainButton {
                                text: qsTr("Remove")
                                destructive: true
                                onClicked: sidebarConfig.removeSection(csRow.modelData.id, false)
                            }
                        }
                    }
                }

                // ── Shelf ──
                ColumnLayout {
                    visible: prefs.category === "shelf"
                    Layout.fillWidth: true
                    spacing: 10
                    StashText {
                        Layout.fillWidth: true
                        color: theme.foreground
                        text: typeof shelf !== "undefined" && shelf
                            ? qsTr("%1 item(s) on Shelf (%2 pinned).").arg(shelf.count).arg(shelf.pinnedCount)
                            : ""
                    }
                    StashText {
                        Layout.fillWidth: true
                        size: 12
                        wrapMode: Text.Wrap
                        color: theme.secondaryForeground
                        text: qsTr("Unpinned Shelf items expire when the last normal window closes. Only explicitly pinned safe local references persist.")
                    }
                    RowLayout {
                        spacing: 8
                        PlainButton {
                            text: qsTr("Clear Unpinned")
                            enabled: typeof shelf !== "undefined" && !!shelf && shelf.count > shelf.pinnedCount
                            onClicked: {
                                shelf.clearUnpinned()
                                prefs.statusNotice = qsTr("Cleared unpinned Shelf references.")
                            }
                        }
                        PlainButton {
                            text: qsTr("Clear All Pins")
                            destructive: true
                            enabled: typeof shelf !== "undefined" && !!shelf && shelf.count > 0
                            onClicked: {
                                shelf.clearAll()
                                prefs.statusNotice = qsTr("Cleared all Shelf references and saved pins.")
                            }
                        }
                    }
                }

                // ── Keyboard & Actions (9.4) ──
                ColumnLayout {
                    visible: prefs.category === "keyboard"
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        StashText { text: qsTr("Profile:"); color: theme.foreground }
                        ComboBox {
                            id: profileCombo
                            Layout.fillWidth: true
                            model: typeof actionRegistry !== "undefined" && actionRegistry ? actionRegistry.profiles : []
                            textRole: "name"
                            valueRole: "id"
                            currentIndex: {
                                if (typeof actionRegistry === "undefined" || !actionRegistry) return 0
                                const target = prefs.pendingProfile || actionRegistry.profile
                                const idx = model.findIndex(p => p.id === target)
                                return idx >= 0 ? idx : 0
                            }
                            onActivated: {
                                const chosen = currentValue
                                if (chosen === actionRegistry.profile) {
                                    prefs.pendingProfile = ""
                                    prefs.profileDiff = []
                                } else {
                                    prefs.pendingProfile = chosen
                                    prefs.profileDiff = actionRegistry.previewProfile(chosen)
                                }
                            }
                        }
                        PlainButton {
                            visible: prefs.pendingProfile.length > 0
                            text: qsTr("Apply Profile")
                            primary: true
                            onClicked: {
                                actionRegistry.applyProfile(prefs.pendingProfile)
                                prefs.statusNotice = qsTr("Applied keymap profile: %1").arg(prefs.pendingProfile)
                                prefs.pendingProfile = ""
                                prefs.profileDiff = []
                                prefs.refreshRegistryState()
                            }
                        }
                    }

                    // Effect preview before applying a profile switch (9.4).
                    Rectangle {
                        visible: prefs.pendingProfile.length > 0
                        Layout.fillWidth: true
                        implicitHeight: diffCol.implicitHeight + 12
                        color: Qt.alpha(theme.accent, 0.08)
                        border.width: 1
                        border.color: Qt.alpha(theme.accent, 0.3)
                        radius: Math.min(4, theme.radius)
                        ColumnLayout {
                            id: diffCol
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 2
                            StashText {
                                size: 11
                                font.weight: Font.DemiBold
                                color: theme.brightForeground
                                text: qsTr("Changes (%1):").arg(prefs.profileDiff.length)
                            }
                            Repeater {
                                model: prefs.profileDiff.slice(0, 8)
                                StashText {
                                    required property var modelData
                                    size: 11
                                    color: theme.secondaryForeground
                                    text: modelData.name + ": " + (modelData.before.join(", ") || qsTr("Unbound"))
                                          + " → " + (modelData.after.join(", ") || qsTr("Unbound"))
                                }
                            }
                        }
                    }

                    // Conflict diagnostics per overlapping scope (9.4).
                    Rectangle {
                        visible: prefs.conflictsList.length > 0
                        Layout.fillWidth: true
                        implicitHeight: conflictCol.implicitHeight + 12
                        color: Qt.alpha(theme.red, 0.10)
                        border.width: 1
                        border.color: Qt.alpha(theme.red, 0.4)
                        radius: Math.min(4, theme.radius)
                        ColumnLayout {
                            id: conflictCol
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 2
                            StashText {
                                size: 11
                                font.weight: Font.DemiBold
                                color: theme.red
                                text: qsTr("Shortcut conflicts (%1):").arg(prefs.conflictsList.length)
                            }
                            Repeater {
                                model: prefs.conflictsList.slice(0, 5)
                                StashText {
                                    required property var modelData
                                    size: 11
                                    color: theme.foreground
                                    text: qsTr("%1: %2 (%3) ↔ %4 (%5)")
                                        .arg(modelData.sequence, modelData.nameA, modelData.scopeA, modelData.nameB, modelData.scopeB)
                                }
                            }
                        }
                    }

                    // Action binding list
                    Repeater {
                        model: typeof actionRegistry !== "undefined" && actionRegistry ? actionRegistry.search(prefs.filterText, {}) : []
                        RowLayout {
                            id: actionRow
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 6
                            StashText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                size: 12
                                color: theme.foreground
                                text: modelData.name
                            }
                            StashText {
                                visible: prefs.editingActionId !== modelData.id
                                size: 11
                                color: modelData.shortcuts.length > 0 ? theme.accent : theme.secondaryForeground
                                text: modelData.shortcuts.length > 0 ? modelData.shortcuts.join(", ") : qsTr("Unbound")
                            }
                            PlainField {
                                visible: prefs.editingActionId === actionRow.modelData.id
                                Layout.preferredWidth: Math.round(140 * theme.textScale)
                                placeholderText: qsTr("Ctrl+Alt+X")
                                text: prefs.bindingDraft
                                onTextEdited: prefs.bindingDraft = text
                                onAccepted: {
                                    const seqs = prefs.bindingDraft.split(",").map(s => s.trim()).filter(s => s.length > 0)
                                    actionRegistry.setShortcuts(actionRow.modelData.id, seqs)
                                    prefs.editingActionId = ""
                                    prefs.refreshRegistryState()
                                }
                            }
                            PlainButton {
                                implicitHeight: Math.round(24 * theme.textScale)
                                text: prefs.editingActionId === actionRow.modelData.id ? qsTr("Cancel") : qsTr("Edit")
                                onClicked: {
                                    if (prefs.editingActionId === actionRow.modelData.id) {
                                        prefs.editingActionId = ""
                                    } else {
                                        prefs.editingActionId = actionRow.modelData.id
                                        prefs.bindingDraft = actionRow.modelData.shortcuts.join(", ")
                                    }
                                }
                            }
                            IconButton {
                                glyph: "close"
                                glyphSize: 12
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                text: qsTr("Unbind")
                                onClicked: {
                                    actionRegistry.clearShortcuts(actionRow.modelData.id)
                                    prefs.refreshRegistryState()
                                }
                            }
                        }
                    }
                }

                // ── Context Menus (9.5) ──
                ColumnLayout {
                    visible: prefs.category === "menus"
                    Layout.fillWidth: true
                    spacing: 4
                    StashText {
                        Layout.fillWidth: true
                        size: 12
                        wrapMode: Text.Wrap
                        color: theme.secondaryForeground
                        text: qsTr("Reorder or hide optional context-menu actions. Essential recovery actions remain visible.")
                    }
                    Repeater {
                        model: prefs.menuItems
                        RowLayout {
                            id: menuRow
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: 6
                            StashCheckBox {
                                enabled: !menuRow.modelData.essential
                                checked: menuRow.modelData.visible
                                text: menuRow.modelData.name + (menuRow.modelData.essential ? qsTr(" (required)") : "")
                                onToggled: {
                                    actionRegistry.setMenuItemVisible(menuRow.modelData.id, checked)
                                    prefs.refreshRegistryState()
                                }
                                Layout.fillWidth: true
                            }
                            IconButton {
                                glyph: "back"
                                rotation: 90
                                glyphSize: 11
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                enabled: menuRow.index > 0
                                text: qsTr("Move up")
                                onClicked: {
                                    actionRegistry.moveMenuItem(menuRow.modelData.id, -1)
                                    prefs.refreshRegistryState()
                                }
                            }
                            IconButton {
                                glyph: "forward"
                                rotation: 90
                                glyphSize: 11
                                implicitWidth: Math.round(22 * theme.textScale)
                                implicitHeight: Math.round(22 * theme.textScale)
                                enabled: menuRow.index < prefs.menuItems.length - 1
                                text: qsTr("Move down")
                                onClicked: {
                                    actionRegistry.moveMenuItem(menuRow.modelData.id, 1)
                                    prefs.refreshRegistryState()
                                }
                            }
                        }
                    }
                }

                // ── Advanced ──
                ColumnLayout {
                    visible: prefs.category === "advanced"
                    Layout.fillWidth: true
                    spacing: 10
                    StashText { size: 12; font.weight: Font.DemiBold; color: theme.brightForeground; text: qsTr("Files & Transfers Defaults") }
                    RowLayout {
                        visible: prefs.matches("conflict default ask skip keep both replace")
                        Layout.fillWidth: true
                        spacing: 6
                        StashText { Layout.fillWidth: true; text: qsTr("Default conflict policy"); color: theme.foreground }
                        Repeater {
                            model: [{ id: "ask", label: qsTr("Ask") }, { id: "skip", label: qsTr("Skip") }, { id: "keepBoth", label: qsTr("Keep Both") }]
                            PlainButton {
                                required property var modelData
                                text: modelData.label
                                primary: !!prefs.host && prefs.host.defaultConflictPolicy === modelData.id
                                onClicked: prefs.setPref("defaultConflictPolicy", modelData.id)
                            }
                        }
                    }
                    RowLayout {
                        visible: prefs.matches("queue policy sequential")
                        Layout.fillWidth: true
                        spacing: 6
                        StashText { Layout.fillWidth: true; text: qsTr("Transfer queue policy"); color: theme.foreground }
                        Repeater {
                            model: [{ id: "sequential", label: qsTr("Sequential") }, { id: "parallel-read", label: qsTr("Parallel Reads") }]
                            PlainButton {
                                required property var modelData
                                text: modelData.label
                                primary: !!prefs.host && prefs.host.queuePolicy === modelData.id
                                onClicked: prefs.setPref("queuePolicy", modelData.id)
                            }
                        }
                    }
                    StashCheckBox {
                        visible: prefs.matches("preserve times permissions copy")
                        text: qsTr("Preserve modification times & permissions on copy")
                        checked: !prefs.host || prefs.host.preserveTimesPerms
                        onToggled: prefs.setPref("preserveTimesPerms", checked)
                    }
                    StashCheckBox {
                        visible: prefs.matches("verify copy sha256 checksum")
                        text: qsTr("Verify copied files with SHA-256 by default")
                        checked: !!prefs.host && prefs.host.verifyCopyDefault
                        onToggled: prefs.setPref("verifyCopyDefault", checked)
                    }
                    RowLayout {
                        visible: prefs.matches("quick look preview cache limit mb")
                        Layout.fillWidth: true
                        spacing: 6
                        StashText { Layout.fillWidth: true; text: qsTr("Quick Look cache limit"); color: theme.foreground }
                        Repeater {
                            model: [64, 128, 256, 512]
                            PlainButton {
                                required property int modelData
                                text: modelData + " MB"
                                primary: !!prefs.host && prefs.host.quickLookCacheMb === modelData
                                onClicked: prefs.setPref("quickLookCacheMb", modelData)
                            }
                        }
                    }
                    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Qt.alpha(theme.foreground, 0.12) }
                    StashText { size: 12; font.weight: Font.DemiBold; color: theme.brightForeground; text: qsTr("Plugin Diagnostics (redacted)") }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 84
                        color: Qt.alpha(theme.background, 0.65)
                        border.width: 1
                        border.color: Qt.alpha(theme.foreground, 0.14)
                        radius: Math.min(theme.radius, 6)
                        clip: true
                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 6
                            contentHeight: diagText.implicitHeight
                            clip: true
                            StashText {
                                id: diagText
                                width: parent.width
                                size: 11
                                font.family: theme.fontFamily
                                wrapMode: Text.Wrap
                                color: theme.secondaryForeground
                                text: {
                                    if (typeof plugins === "undefined" || !plugins || !plugins.catalog)
                                        return qsTr("No plugin diagnostics available.")
                                    const lines = []
                                    for (let i = 0; i < plugins.catalog.length; ++i) {
                                        const p = plugins.catalog[i]
                                        if (p.lastError)
                                            lines.push(p.id + " (" + (p.failureCount || 0) + "): " + p.lastError)
                                    }
                                    return lines.length > 0 ? lines.join("\n") : qsTr("All active plugins healthy — no errors logged.")
                                }
                            }
                        }
                    }
                    PlainButton {
                        text: qsTr("Open Command Palette…")
                        onClicked: {
                            prefs.close()
                            if (prefs.host && prefs.host.openCommandPalette)
                                prefs.host.openCommandPalette()
                        }
                    }
                    PlainButton {
                        text: qsTr("Reset All Preferences, Keymap & Menus")
                        destructive: true
                        onClicked: {
                            if (typeof actionRegistry !== "undefined" && actionRegistry)
                                actionRegistry.resetAll()
                            windows.clearSessionData()
                            prefs.setPref("startupMode", "home")
                            prefs.setPref("startupFolder", "")
                            prefs.setPref("hoverPeek", false)
                            prefs.setPref("viewMode", "columns")
                            prefs.setPref("zoom", 1.0)
                            prefs.setPref("sidebarSize", 190)
                            prefs.setPref("columnRatios", ({}))
                            prefs.refreshRegistryState()
                            prefs.statusNotice = qsTr("All preferences reset to defaults.")
                        }
                    }
                }
            }
        }
    }

    StashText {
        visible: prefs.statusNotice.length > 0
        Layout.fillWidth: true
        size: 12
        color: theme.accent
        text: prefs.statusNotice
    }

    actions: [
        PlainButton {
            text: qsTr("Close")
            primary: true
            onClicked: prefs.close()
        }
    ]
}
