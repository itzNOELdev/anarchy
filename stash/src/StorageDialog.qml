import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "Format.js" as Format

// Storage, drives, encrypted unlock, external device guidance and on-demand
// disk usage breakdown (Phase 14.4-14.6). App-local display labels never touch
// the filesystem label; busy blockers are inspected read-only and never killed.
StashDialog {
    id: dlg
    objectName: "storageDialog"

    property int tab: 0 // 0=Drives, 1=Disk Usage
    property string unlockTarget: ""
    property string usageRoot: ""
    property var usageHistory: []
    property var blockers: []
    property string blockerPath: ""
    property string labelEditKey: ""

    title: qsTr("Storage & Devices")
    cardWidth: 680
    onScrimClicked: close()

    function openDialog(startPath, initialTab) {
        tab = initialTab || 0
        usageRoot = startPath || places.home
        usageHistory = []
        unlockTarget = ""
        blockers = []
        blockerPath = ""
        labelEditKey = ""
        if (typeof storage !== "undefined" && storage)
            storage.refresh()
        up = true
        closeBtn.forceActiveFocus()
    }

    function close() {
        if (typeof storage !== "undefined" && storage)
            storage.cancelDiskUsage()
        unlockField.text = ""
        unlockTarget = ""
        up = false
    }

    Keys.onEscapePressed: dlg.close()

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        PlainButton { text: qsTr("Drives & Devices"); primary: dlg.tab === 0; onClicked: dlg.tab = 0 }
        PlainButton { text: qsTr("Disk Usage"); primary: dlg.tab === 1; onClicked: dlg.tab = 1 }
        Item { Layout.fillWidth: true }
        PlainButton {
            visible: dlg.tab === 0
            text: qsTr("Refresh")
            onClicked: storage.refresh()
        }
    }

    // --- Drives & Devices tab ---
    Flickable {
        visible: dlg.tab === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(380, Math.max(180, drivesCol.implicitHeight + 8))
        contentHeight: drivesCol.implicitHeight
        clip: true

        ColumnLayout {
            id: drivesCol
            width: parent.width
            spacing: 10

            Repeater {
                model: typeof storage !== "undefined" && storage ? storage.drives : []
                Rectangle {
                    id: drvCard
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: drvInner.implicitHeight + 16
                    color: Qt.alpha(theme.lighterBackground, 0.7)
                    border.width: 1
                    border.color: Qt.alpha(theme.foreground, 0.16)
                    radius: Math.min(theme.radius, 8)

                    ColumnLayout {
                        id: drvInner
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Glyph { name: "drive"; size: 16; color: theme.accent }
                            StashText {
                                Layout.fillWidth: true; size: 13; font.weight: Font.DemiBold
                                color: theme.brightForeground; elide: Text.ElideRight
                                text: drvCard.modelData.name + " · " + Format.size(drvCard.modelData.size || 0)
                            }
                            StashText {
                                size: 11; color: theme.secondaryForeground
                                text: (drvCard.modelData.bus || "")
                                    + (drvCard.modelData.removable ? qsTr(" · Removable") : "")
                                    + (drvCard.modelData.hintSystem ? qsTr(" · System") : "")
                                    + (drvCard.modelData.readOnly ? qsTr(" · Read-Only") : "")
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            PlainButton {
                                text: qsTr("Display Label")
                                onClicked: {
                                    dlg.labelEditKey = drvCard.modelData.id || drvCard.modelData.block
                                    labelField.text = drvCard.modelData.localLabel || ""
                                }
                            }
                            PlainButton {
                                visible: !!drvCard.modelData.canEject
                                text: qsTr("Eject")
                                onClicked: storage.ejectDrive(drvCard.modelData.id)
                            }
                            PlainButton {
                                visible: !!drvCard.modelData.canPowerOff && !drvCard.modelData.hintSystem
                                text: qsTr("Power Off / Safely Remove")
                                onClicked: storage.powerOffDrive(drvCard.modelData.drive)
                            }
                        }

                        Repeater {
                            model: drvCard.modelData.partitions || []
                            RowLayout {
                                id: partRow
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                StashText {
                                    Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.foreground
                                    text: (partRow.modelData.localLabel || partRow.modelData.label || partRow.modelData.device)
                                        + " (" + (partRow.modelData.type || qsTr("unknown")) + ")"
                                        + (partRow.modelData.mounted
                                            ? " · " + partRow.modelData.mountPath
                                              + (partRow.modelData.capacity > 0
                                                  ? " · " + Format.size(partRow.modelData.usedBytes) + " / " + Format.size(partRow.modelData.capacity)
                                                  : "")
                                              + (partRow.modelData.readOnly ? qsTr(" [RO]") : "")
                                            : qsTr(" · unmounted"))
                                }
                                PlainButton {
                                    visible: !!partRow.modelData.canMount
                                    text: qsTr("Mount")
                                    onClicked: storage.mountVolume(partRow.modelData.block)
                                }
                                PlainButton {
                                    visible: !!partRow.modelData.canUnmount
                                    text: qsTr("Unmount")
                                    onClicked: storage.unmountVolume(partRow.modelData.block)
                                }
                                PlainButton {
                                    visible: !!partRow.modelData.canUnmount
                                    text: qsTr("Blockers")
                                    onClicked: {
                                        dlg.blockerPath = partRow.modelData.mountPath
                                        dlg.blockers = storage.busyBlockers(partRow.modelData.mountPath)
                                    }
                                }
                                PlainButton {
                                    visible: !!partRow.modelData.canUnlock
                                    text: qsTr("Unlock…")
                                    onClicked: {
                                        dlg.unlockTarget = partRow.modelData.block
                                        unlockField.text = ""
                                    }
                                }
                                PlainButton {
                                    visible: !!partRow.modelData.canLock
                                    text: qsTr("Lock")
                                    onClicked: storage.lockVolume(partRow.modelData.cryptoBacking || partRow.modelData.block)
                                }
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: typeof storage !== "undefined" && !!storage && storage.externalDevices.length > 0
                Layout.fillWidth: true
                spacing: 4
                StashText { size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Phones & Cameras (Session Providers)") }
                Repeater {
                    model: typeof storage !== "undefined" && storage ? storage.externalDevices : []
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        StashText {
                            Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.foreground
                            text: modelData.name + " (" + modelData.kind.toUpperCase() + ") — " + modelData.hint
                        }
                        StashText { size: 11; color: modelData.mounted ? theme.green : theme.secondaryForeground; text: modelData.mounted ? qsTr("Mounted") : qsTr("Available") }
                    }
                }
            }
        }
    }

    RowLayout {
        visible: dlg.tab === 0 && dlg.labelEditKey.length > 0
        Layout.fillWidth: true
        spacing: 8
        PlainField { id: labelField; Layout.fillWidth: true; placeholderText: qsTr("App-local display label (does not rename filesystem)") }
        PlainButton {
            text: qsTr("Save Label")
            onClicked: { storage.setDisplayLabel(dlg.labelEditKey, labelField.text); dlg.labelEditKey = "" }
        }
        PlainButton { text: qsTr("Cancel"); onClicked: dlg.labelEditKey = "" }
    }

    RowLayout {
        visible: dlg.tab === 0 && dlg.unlockTarget.length > 0
        Layout.fillWidth: true
        spacing: 8
        PlainField {
            id: unlockField
            Layout.fillWidth: true
            echoMode: TextInput.Password
            placeholderText: qsTr("Passphrase (never stored)")
        }
        PlainButton {
            text: qsTr("Unlock")
            onClicked: {
                const target = dlg.unlockTarget
                const pw = unlockField.text
                unlockField.text = ""
                dlg.unlockTarget = ""
                storage.unlockVolume(target, pw)
            }
        }
        PlainButton { text: qsTr("Cancel"); onClicked: { unlockField.text = ""; dlg.unlockTarget = "" } }
    }

    Rectangle {
        visible: dlg.tab === 0 && dlg.blockerPath.length > 0
        Layout.fillWidth: true
        implicitHeight: blkCol.implicitHeight + 12
        color: Qt.alpha(theme.yellow, 0.12)
        border.width: 1
        border.color: theme.yellow
        radius: Math.min(theme.radius, 6)
        ColumnLayout {
            id: blkCol
            anchors.fill: parent
            anchors.margins: 6
            spacing: 4
            StashText {
                Layout.fillWidth: true; size: 12; color: theme.brightForeground
                text: dlg.blockers.length > 0
                    ? qsTr("Known processes using %1 (read-only; never auto-killed):").arg(dlg.blockerPath)
                    : qsTr("No readable user processes found using %1.").arg(dlg.blockerPath)
            }
            Repeater {
                model: dlg.blockers
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    StashText {
                        Layout.fillWidth: true; size: 11; font.family: theme.fontFamily; color: theme.foreground
                        elide: Text.ElideRight
                        text: "PID " + modelData.pid + " · " + modelData.name + " · " + modelData.reason
                    }
                    PlainButton {
                        text: qsTr("Reveal")
                        onClicked: {
                            const w = dlg.Window.window
                            if (w && w.activePane && dlg.blockerPath) {
                                w.activePane.paneBackend.navigate(dlg.blockerPath)
                                dlg.close()
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Disk Usage tab (14.6) ---
    ColumnLayout {
        visible: dlg.tab === 1
        Layout.fillWidth: true
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            PlainButton {
                visible: dlg.usageHistory.length > 0
                text: qsTr("Back")
                onClicked: {
                    const prev = dlg.usageHistory[dlg.usageHistory.length - 1]
                    dlg.usageHistory = dlg.usageHistory.slice(0, dlg.usageHistory.length - 1)
                    dlg.usageRoot = prev
                    storage.startDiskUsage(prev)
                }
            }
            PlainField {
                Layout.fillWidth: true
                text: dlg.usageRoot
                onTextChanged: dlg.usageRoot = text
                placeholderText: qsTr("Folder to scan")
            }
            PlainButton {
                visible: typeof storage !== "undefined" && !!storage && !storage.scanningUsage
                text: qsTr("Scan")
                onClicked: storage.startDiskUsage(dlg.usageRoot)
            }
            PlainButton {
                visible: typeof storage !== "undefined" && !!storage && storage.scanningUsage
                text: qsTr("Cancel")
                onClicked: storage.cancelDiskUsage()
            }
        }
        StashText {
            visible: typeof storage !== "undefined" && !!storage && storage.usageResult && storage.usageResult.totalBytes !== undefined
            size: 12; color: theme.secondaryForeground
            text: storage.usageResult
                ? qsTr("Total: %1 · Same mount, no symlinks").arg(Format.size(storage.usageResult.totalBytes || 0))
                  + (storage.usageResult.partial ? qsTr(" · Partial result") : "")
                : ""
        }
        // Proportional stacked treemap strip for top children (Phase 14.6).
        Row {
            visible: typeof storage !== "undefined" && !!storage && storage.usageResult && (storage.usageResult.items || []).length > 0
            Layout.fillWidth: true
            height: 16
            spacing: 2
            clip: true
            Repeater {
                model: (typeof storage !== "undefined" && storage && storage.usageResult && storage.usageResult.items)
                    ? storage.usageResult.items.slice(0, 8) : []
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property var palette: [theme.accent, theme.green, theme.cyan, theme.yellow, theme.magenta, theme.blue, theme.red, theme.secondaryForeground]
                    width: Math.max(4, Math.floor((parent.width - 14) * (modelData.share || 0)))
                    height: 16
                    radius: 2
                    color: palette[index % palette.length]
                    StashToolTip { visible: tmHover.hovered; text: modelData.name + " · " + Format.size(modelData.bytes || 0) }
                    HoverHandler { id: tmHover }
                }
            }
        }
        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: 240
            contentHeight: usageCol.implicitHeight
            clip: true
            ColumnLayout {
                id: usageCol
                width: parent.width
                spacing: 4
                Repeater {
                    model: (typeof storage !== "undefined" && storage && storage.usageResult && storage.usageResult.items) ? storage.usageResult.items : []
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        StashText {
                            Layout.preferredWidth: 220; size: 12; elide: Text.ElideMiddle
                            color: modelData.isDir ? theme.accent : theme.foreground
                            text: (modelData.isDir ? "▸ " : "") + modelData.name
                            TapHandler {
                                enabled: !!modelData.isDir
                                onTapped: {
                                    const nextHist = dlg.usageHistory.slice()
                                    nextHist.push(dlg.usageRoot)
                                    dlg.usageHistory = nextHist
                                    dlg.usageRoot = modelData.path
                                    storage.startDiskUsage(modelData.path)
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; implicitHeight: 8; radius: 4; color: Qt.alpha(theme.foreground, 0.14)
                            Rectangle {
                                width: parent.width * Math.max(0.01, modelData.share || 0)
                                height: parent.height; radius: 4; color: theme.accent
                            }
                        }
                        StashText { Layout.preferredWidth: 80; horizontalAlignment: Text.AlignRight; size: 12; color: theme.secondaryForeground; text: Format.size(modelData.bytes || 0) }
                    }
                }
            }
        }
    }

    StashText {
        visible: typeof storage !== "undefined" && !!storage && storage.lastNotice.length > 0
        Layout.fillWidth: true; size: 12; color: theme.green; text: storage.lastNotice
    }
    StashText {
        visible: typeof storage !== "undefined" && !!storage && storage.lastError.length > 0
        Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.red; text: storage.lastError
    }

    actions: [
        PlainButton { id: closeBtn; text: qsTr("Close"); onClicked: dlg.close() }
    ]
}
