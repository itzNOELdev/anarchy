import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs
import "Format.js" as Format

// Resizable single- and multi-selection Properties dialog (Phase 14.1-14.3).
// General (name, location, type, logical/allocated sizes, timestamps, default app),
// Permissions (owner/group/mode, effective access, symlink target, ACL, xattrs,
// recursive scope preview without symlink/mount traversal), and Details (media,
// checksum, tags, deduplicated async totals with cancel & partial indicators).
StashDialog {
    id: dlg
    objectName: "propertiesDialog"

    property var paths: []
    property var info: ({})
    property int tab: 0 // 0=General, 1=Permissions, 2=Details
    property string checksumText: ""
    property var chmodPreview: null
    property bool confirmRecursive: false
    property string statusText: ""
    property string errorText: ""
    property int extraWidth: 0

    title: info.multi ? qsTr("Properties · %1 items").arg(info.count || 0) : qsTr("Properties")
    cardWidth: Math.min(Math.max(460, (dlg.Window.window ? dlg.Window.window.width - 48 : 760)), Math.max(460, 540 + extraWidth))
    onScrimClicked: close()

    function openFor(pathList) {
        paths = pathList ? pathList.slice() : []
        tab = 0
        checksumText = ""
        chmodPreview = null
        confirmRecursive = false
        statusText = ""
        errorText = ""
        if (typeof fileProps !== "undefined" && fileProps) {
            info = fileProps.inspect(paths)
            renameField.text = info.multi ? "" : (info.name || "")
            modeField.text = info.modeOctal || ""
            if (info.multi || info.isDir)
                fileProps.startSizeScan(paths)
        }
        up = true
        closeBtn.forceActiveFocus()
    }

    function close() {
        if (typeof fileProps !== "undefined" && fileProps)
            fileProps.cancelSizeScan()
        up = false
    }

    readonly property var scanData: (typeof fileProps !== "undefined" && fileProps) ? fileProps.scanResult : ({})
    readonly property bool isScanning: (typeof fileProps !== "undefined" && fileProps) ? fileProps.scanning : false
    readonly property var itemTagIds: {
        if (info.multi || paths.length !== 1 || typeof tagStore === "undefined" || !tagStore)
            return []
        void tagStore.revision
        return tagStore.tagsFor(paths[0]).map(t => t.id)
    }

    Keys.onEscapePressed: dlg.close()

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [qsTr("General"), qsTr("Permissions"), qsTr("Details")]
            PlainButton {
                required property string modelData
                required property int index
                text: modelData
                primary: dlg.tab === index
                onClicked: dlg.tab = index
            }
        }
        Item { Layout.fillWidth: true }
        PlainButton {
            text: dlg.extraWidth > 0 ? qsTr("Compact") : qsTr("Wider")
            onClicked: dlg.extraWidth = dlg.extraWidth > 0 ? 0 : 180
        }
        Rectangle {
            Layout.preferredWidth: 10
            Layout.preferredHeight: 24
            color: resizeArea.containsMouse || resizeArea.pressed ? Qt.alpha(theme.accent, 0.35) : "transparent"
            radius: 3
            StashText { anchors.centerIn: parent; size: 11; color: theme.secondaryForeground; text: "⋮" }
            MouseArea {
                id: resizeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeHorCursor
                property real startX: 0
                property int startExtra: 0
                onPressed: (mouse) => {
                    startX = mapToGlobal(mouse.x, mouse.y).x
                    startExtra = dlg.extraWidth
                }
                onPositionChanged: (mouse) => {
                    if (!pressed) return
                    const dx = mapToGlobal(mouse.x, mouse.y).x - startX
                    dlg.extraWidth = Math.max(-80, Math.min(420, Math.round(startExtra + dx * 2)))
                }
            }
        }
    }

    // --- General tab (14.1) ---
    ColumnLayout {
        visible: dlg.tab === 0
        Layout.fillWidth: true
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Glyph { name: dlg.info.isDir ? "folder" : "file"; size: 28; color: theme.accent }
            PlainField {
                id: renameField
                visible: !dlg.info.multi
                Layout.fillWidth: true
                text: dlg.info.name || ""
                placeholderText: qsTr("Name")
                onAccepted: {
                    if (dlg.paths.length === 1 && text.trim().length > 0 && text.trim() !== dlg.info.name) {
                        fileOps.rename(dlg.paths[0], text.trim())
                        dlg.statusText = qsTr("Rename requested.")
                    }
                }
            }
            PlainButton {
                visible: !dlg.info.multi
                text: qsTr("Rename")
                onClicked: {
                    const next = renameField.text.trim()
                    if (dlg.paths.length === 1 && next.length > 0 && next !== dlg.info.name) {
                        fileOps.rename(dlg.paths[0], next)
                        dlg.statusText = qsTr("Rename requested.")
                    }
                }
            }
            StashText {
                visible: !!dlg.info.multi
                Layout.fillWidth: true
                size: 14
                font.weight: Font.DemiBold
                color: theme.brightForeground
                text: dlg.info.name || ""
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 14
            rowSpacing: 5

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Location") }
            StashText { Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.foreground; text: dlg.info.location || qsTr("Unknown") }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Type") }
            StashText {
                Layout.fillWidth: true; size: 12; color: theme.foreground
                text: (dlg.info.mixed && dlg.info.mixed.type) ? qsTr("Mixed") : (dlg.info.type || qsTr("Unknown"))
            }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("MIME") }
            StashText { Layout.fillWidth: true; size: 12; color: theme.secondaryForeground; text: dlg.info.multi ? qsTr("Multiple") : (dlg.info.mimeType || qsTr("Unknown")) }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Logical Size") }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                StashText {
                    size: 12; color: theme.foreground
                    text: (dlg.info.multi || dlg.info.isDir) && dlg.scanData.logicalSize !== undefined
                        ? Format.size(dlg.scanData.logicalSize) + (dlg.scanData.partial ? qsTr(" (partial)") : "")
                        : Format.size(dlg.info.logicalSize || 0)
                }
                PlainButton {
                    visible: dlg.isScanning
                    text: qsTr("Cancel Scan")
                    onClicked: fileProps.cancelSizeScan()
                }
            }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Allocated Size") }
            StashText {
                Layout.fillWidth: true; size: 12; color: theme.foreground
                text: (dlg.info.multi || dlg.info.isDir) && dlg.scanData.allocatedSize !== undefined
                    ? Format.size(dlg.scanData.allocatedSize)
                    : Format.size(dlg.info.allocatedSize || 0)
            }

            StashText { visible: !!(dlg.info.multi || dlg.info.isDir); size: 12; color: theme.secondaryForeground; text: qsTr("Contents") }
            StashText {
                visible: !!(dlg.info.multi || dlg.info.isDir)
                Layout.fillWidth: true; size: 12; color: theme.foreground
                text: dlg.isScanning
                    ? qsTr("Scanning (deduplicated, same mount)…")
                    : (dlg.scanData.fileCount !== undefined
                        ? qsTr("%1 files, %2 folders").arg(dlg.scanData.fileCount).arg(dlg.scanData.dirCount)
                          + (dlg.scanData.inaccessibleCount > 0 ? qsTr(" · %1 unreadable").arg(dlg.scanData.inaccessibleCount) : "")
                          + (dlg.scanData.cancelled ? qsTr(" · cancelled") : "")
                        : qsTr("%1 files, %2 folders").arg(dlg.info.fileCount || 0).arg(dlg.info.dirCount || 0))
            }

            StashText { visible: !dlg.info.multi; size: 12; color: theme.secondaryForeground; text: qsTr("Created") }
            StashText { visible: !dlg.info.multi; Layout.fillWidth: true; size: 12; color: theme.foreground; text: dlg.info.created || qsTr("Unknown") }

            StashText { visible: !dlg.info.multi; size: 12; color: theme.secondaryForeground; text: qsTr("Modified") }
            StashText { visible: !dlg.info.multi; Layout.fillWidth: true; size: 12; color: theme.foreground; text: dlg.info.modified || qsTr("Unknown") }

            StashText { visible: !dlg.info.multi; size: 12; color: theme.secondaryForeground; text: qsTr("Accessed") }
            StashText { visible: !dlg.info.multi; Layout.fillWidth: true; size: 12; color: theme.foreground; text: dlg.info.accessed || qsTr("Unknown") }

            StashText { visible: !dlg.info.multi; size: 12; color: theme.secondaryForeground; text: qsTr("Default App") }
            RowLayout {
                visible: !dlg.info.multi
                Layout.fillWidth: true
                spacing: 8
                StashText { Layout.fillWidth: true; size: 12; elide: Text.ElideRight; color: theme.foreground; text: dlg.info.defaultApp || qsTr("Unknown") }
                PlainButton {
                    visible: !dlg.info.isDir && dlg.paths.length === 1
                    text: qsTr("Change…")
                    onClicked: {
                        const w = dlg.Window.window
                        if (w && w.activePane && w.activePane.openOpenWith) {
                            const p = dlg.paths[0], m = dlg.info.mimeType || ""
                            dlg.close()
                            w.activePane.openOpenWith(p, m)
                        }
                    }
                }
                PlainButton {
                    visible: !!dlg.info.isDir && dlg.paths.length === 1 && typeof sidebarConfig !== "undefined" && !!sidebarConfig
                    text: qsTr("Custom Icon…")
                    onClicked: propIconPicker.open()
                }
            }
        }
        FileDialog {
            id: propIconPicker
            title: qsTr("Choose Custom Folder Icon")
            nameFilters: [qsTr("Icons (*.svg *.png *.webp)")]
            onAccepted: {
                const iconPath = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
                if (dlg.paths.length === 1 && typeof sidebarConfig !== "undefined" && sidebarConfig) {
                    const cur = sidebarConfig.itemStyle(dlg.paths[0])
                    sidebarConfig.setItemStyle(dlg.paths[0], (cur && cur.color) ? cur.color : "", iconPath)
                    dlg.statusText = qsTr("Folder icon updated.")
                }
            }
        }
    }

    // --- Permissions tab (14.2) ---
    ColumnLayout {
        visible: dlg.tab === 1
        Layout.fillWidth: true
        spacing: 8

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 14
            rowSpacing: 5

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Owner") }
            StashText {
                Layout.fillWidth: true; size: 12; color: theme.foreground
                text: (dlg.info.mixed && dlg.info.mixed.owner) ? qsTr("Mixed") : (dlg.info.owner || qsTr("Unknown"))
            }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Group") }
            StashText {
                Layout.fillWidth: true; size: 12; color: theme.foreground
                text: (dlg.info.mixed && dlg.info.mixed.group) ? qsTr("Mixed") : (dlg.info.group || qsTr("Unknown"))
            }

            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Mode Bits") }
            StashText {
                Layout.fillWidth: true; size: 12; font.family: theme.fontFamily; color: theme.foreground
                text: (dlg.info.mixed && dlg.info.mixed.mode)
                    ? qsTr("Mixed")
                    : ((dlg.info.modeOctal || "----") + "  " + (dlg.info.modeString || ""))
            }

            StashText { visible: !dlg.info.multi; size: 12; color: theme.secondaryForeground; text: qsTr("Effective Access") }
            StashText {
                visible: !dlg.info.multi; Layout.fillWidth: true; size: 12; color: theme.foreground
                text: qsTr("Read: %1 · Write: %2 · Execute: %3")
                    .arg(dlg.info.effectiveRead ? qsTr("Yes") : qsTr("No"))
                    .arg(dlg.info.effectiveWrite ? qsTr("Yes") : qsTr("No"))
                    .arg(dlg.info.effectiveExecute ? qsTr("Yes") : qsTr("No"))
            }

            StashText { visible: !!dlg.info.isSymlink; size: 12; color: theme.secondaryForeground; text: qsTr("Link Target") }
            StashText {
                visible: !!dlg.info.isSymlink; Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.accent
                text: dlg.info.symlinkTarget || qsTr("Unknown")
            }
        }

        RowLayout {
            visible: !dlg.info.multi && !!dlg.info.canEditPermissions
            Layout.fillWidth: true
            spacing: 8
            StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Octal Mode") }
            PlainField {
                id: modeField
                implicitWidth: 96
                font.family: theme.fontFamily
                placeholderText: "0644"
            }
            PlainButton {
                text: qsTr("Apply")
                onClicked: {
                    const res = fileProps.applyPermissions(dlg.paths[0], modeField.text, false)
                    if (res.ok) {
                        dlg.errorText = ""
                        dlg.statusText = qsTr("Permissions updated.")
                        dlg.info = fileProps.inspect(dlg.paths)
                    } else {
                        dlg.statusText = ""
                        dlg.errorText = res.error || qsTr("Could not change permissions.")
                    }
                }
            }
            PlainButton {
                visible: !!dlg.info.isDir
                text: qsTr("Preview Recursive…")
                onClicked: {
                    dlg.chmodPreview = fileProps.previewChmodScope(dlg.paths[0], true)
                    dlg.confirmRecursive = true
                }
            }
        }

        Rectangle {
            visible: dlg.confirmRecursive && !!dlg.chmodPreview
            Layout.fillWidth: true
            implicitHeight: recCol.implicitHeight + 16
            color: Qt.alpha(theme.yellow, 0.14)
            border.width: 1
            border.color: theme.yellow
            radius: Math.min(theme.radius, 6)
            ColumnLayout {
                id: recCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                StashText {
                    Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.brightForeground
                    text: dlg.chmodPreview && dlg.chmodPreview.error
                        ? dlg.chmodPreview.error
                        : qsTr("Apply %1 recursively to %2 files and %3 folders? (Skips %4 symlinks, %5 mount boundaries, %6 unreadable.)")
                            .arg(modeField.text)
                            .arg(dlg.chmodPreview ? dlg.chmodPreview.files : 0)
                            .arg(dlg.chmodPreview ? dlg.chmodPreview.dirs : 0)
                            .arg(dlg.chmodPreview ? dlg.chmodPreview.skippedSymlinks : 0)
                            .arg(dlg.chmodPreview ? dlg.chmodPreview.skippedMountBoundaries : 0)
                            .arg(dlg.chmodPreview ? dlg.chmodPreview.inaccessible : 0)
                }
                RowLayout {
                    spacing: 8
                    PlainButton {
                        text: qsTr("Apply Recursively")
                        destructive: true
                        onClicked: {
                            const res = fileProps.applyPermissions(dlg.paths[0], modeField.text, true)
                            dlg.confirmRecursive = false
                            if (res.ok) {
                                dlg.errorText = ""
                                dlg.statusText = qsTr("Updated %1 items.").arg(res.changed)
                            } else {
                                dlg.errorText = qsTr("Updated %1, failed %2. %3").arg(res.changed || 0).arg(res.failed || 0).arg(res.error || "")
                            }
                            dlg.info = fileProps.inspect(dlg.paths)
                        }
                    }
                    PlainButton { text: qsTr("Cancel"); onClicked: dlg.confirmRecursive = false }
                }
            }
        }

        RowLayout {
            visible: !dlg.info.multi && !!dlg.info.canEditPermissions
            Layout.fillWidth: true
            spacing: 6
            PlainField { id: ownerField; Layout.fillWidth: true; placeholderText: qsTr("Owner") }
            PlainField { id: groupField; Layout.fillWidth: true; placeholderText: qsTr("Group") }
            PlainButton {
                text: qsTr("Set Owner")
                onClicked: {
                    const res = fileProps.setOwnership(dlg.paths[0], ownerField.text, groupField.text)
                    if (res.ok) {
                        dlg.errorText = ""
                        dlg.statusText = qsTr("Ownership updated.")
                        dlg.info = fileProps.inspect(dlg.paths)
                    } else {
                        dlg.statusText = ""
                        dlg.errorText = res.error || qsTr("Could not change ownership.")
                    }
                }
            }
        }
        RowLayout {
            visible: !dlg.info.multi && !!dlg.info.canEditPermissions
            Layout.fillWidth: true
            spacing: 6
            PlainField { id: xattrNameField; Layout.fillWidth: true; placeholderText: "user.note" }
            PlainField { id: xattrValField; Layout.fillWidth: true; placeholderText: qsTr("Value") }
            PlainButton {
                text: qsTr("Set xattr")
                onClicked: {
                    const res = fileProps.setUserXattr(dlg.paths[0], xattrNameField.text, xattrValField.text)
                    if (res.ok) {
                        dlg.errorText = ""
                        dlg.statusText = qsTr("Attribute saved.")
                        dlg.info = fileProps.inspect(dlg.paths)
                    } else {
                        dlg.statusText = ""
                        dlg.errorText = res.error || qsTr("Could not set attribute.")
                    }
                }
            }
            PlainButton {
                text: qsTr("Remove")
                onClicked: {
                    const res = fileProps.removeUserXattr(dlg.paths[0], xattrNameField.text)
                    if (res.ok) {
                        dlg.errorText = ""
                        dlg.statusText = qsTr("Attribute removed.")
                        dlg.info = fileProps.inspect(dlg.paths)
                    } else {
                        dlg.statusText = ""
                        dlg.errorText = res.error || qsTr("Could not remove attribute.")
                    }
                }
            }
        }

        StashText {
            visible: !dlg.info.multi && !dlg.info.canEditPermissions
            Layout.fillWidth: true; size: 11; color: theme.secondaryForeground
            text: qsTr("Permissions are read-only for this item.")
        }

        StashText {
            visible: !dlg.info.multi && (dlg.info.acl || "").length > 0
            size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("ACLs (read-only)")
        }
        StashText {
            visible: !dlg.info.multi && (dlg.info.acl || "").length > 0
            Layout.fillWidth: true; size: 11; font.family: theme.fontFamily; wrapMode: Text.Wrap
            color: theme.foreground; text: dlg.info.acl || ""
        }

        StashText {
            visible: !dlg.info.multi && (dlg.info.xattrs || []).length > 0
            size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Extended Attributes (read-only)")
        }
        Repeater {
            model: !dlg.info.multi && dlg.info.xattrs ? dlg.info.xattrs : []
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                StashText { size: 11; font.family: theme.fontFamily; color: theme.accent; text: modelData.name }
                StashText { Layout.fillWidth: true; size: 11; elide: Text.ElideRight; color: theme.foreground; text: modelData.value }
            }
        }
    }

    // --- Details tab (14.3) ---
    ColumnLayout {
        visible: dlg.tab === 2
        Layout.fillWidth: true
        spacing: 8

        ColumnLayout {
            visible: !dlg.info.multi && !!dlg.info.media && Object.keys(dlg.info.media).length > 0
            Layout.fillWidth: true
            spacing: 4
            StashText { size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Media Details") }
            Repeater {
                model: (!dlg.info.multi && dlg.info.media) ? Object.keys(dlg.info.media) : []
                RowLayout {
                    required property string modelData
                    Layout.fillWidth: true
                    StashText { size: 12; color: theme.secondaryForeground; text: modelData }
                    StashText { Layout.fillWidth: true; size: 12; color: theme.foreground; text: String(dlg.info.media[modelData]) }
                }
            }
        }

        RowLayout {
            visible: !dlg.info.multi && !dlg.info.isDir
            Layout.fillWidth: true
            spacing: 8
            PlainButton {
                text: qsTr("Compute SHA-256")
                onClicked: {
                    dlg.checksumText = fileProps.computeChecksum(dlg.paths[0], "sha256")
                    if (!dlg.checksumText)
                        dlg.errorText = qsTr("Could not compute checksum.")
                }
            }
            PlainButton {
                visible: dlg.checksumText.length > 0
                text: qsTr("Copy Digest")
                onClicked: {
                    fileOps.yank([dlg.checksumText])
                    dlg.statusText = qsTr("SHA-256 copied.")
                }
            }
        }
        StashText {
            visible: dlg.checksumText.length > 0
            Layout.fillWidth: true; size: 11; font.family: theme.fontFamily; wrapMode: Text.WrapAnywhere
            color: theme.brightForeground; text: dlg.checksumText
        }

        ColumnLayout {
            visible: !dlg.info.multi && typeof tagStore !== "undefined" && !!tagStore
            Layout.fillWidth: true
            spacing: 4
            StashText { size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Tags (click to toggle)") }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: {
                        if (typeof tagStore === "undefined" || !tagStore) return []
                        void tagStore.revision
                        return tagStore.tags
                    }
                    PlainButton {
                        required property var modelData
                        readonly property bool assigned: dlg.itemTagIds.indexOf(modelData.id) >= 0
                        text: (assigned ? "● " : "○ ") + modelData.name
                        primary: assigned
                        onClicked: {
                            if (dlg.paths.length === 1)
                                tagStore.toggle([dlg.paths[0]], modelData.id)
                        }
                    }
                }
            }
        }

        StashText {
            visible: !!dlg.info.multi
            Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.secondaryForeground
            text: qsTr("Totals deduplicate overlapping folders and stop at mount boundaries and symbolic links.")
        }
    }

    StashText {
        visible: dlg.statusText.length > 0
        Layout.fillWidth: true; size: 12; color: theme.green; text: dlg.statusText
    }
    StashText {
        visible: dlg.errorText.length > 0
        Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.red; text: dlg.errorText
    }

    actions: [
        PlainButton {
            id: closeBtn
            text: qsTr("Close")
            onClicked: dlg.close()
        }
    ]
}
