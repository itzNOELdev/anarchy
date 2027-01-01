import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// Confirmed 3-stage duplicate file finder (Phase 13.8):
// size -> 64 KiB head/tail fingerprint -> full SHA-256 verification.
// Distinguishes hard links from separately allocated copies and never allows
// checking every copy in a group for deletion.
StashDialog {
    id: dlg

    property var host: ApplicationWindow.window
    property string rootPath: ""
    property var checkedPaths: []
    property string notice: ""

    title: qsTr("Find Duplicates")
    cardWidth: 700
    onScrimClicked: close()

    function openFor(folder) {
        rootPath = folder || places.home
        checkedPaths = []
        notice = ""
        up = true
        rootField.forceActiveFocus()
    }
    function close() {
        up = false
        if (host && host.activePane)
            host.activePane.focusView()
    }
    Keys.onEscapePressed: dlg.close()

    function toggleCopy(group, path) {
        const next = checkedPaths.slice()
        const idx = next.indexOf(path)
        if (idx >= 0) {
            next.splice(idx, 1)
            checkedPaths = next
            return
        }
        // Safety rule (13.8): never select every copy in a group for deletion!
        let checkedInGroup = 0
        for (const it of group.items)
            if (next.indexOf(it.path) >= 0)
                ++checkedInGroup
        if (checkedInGroup + 1 >= group.items.length) {
            notice = qsTr("At least one copy in each group must remain unselected.")
            return
        }
        notice = ""
        next.push(path)
        checkedPaths = next
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        PlainField {
            id: rootField
            Layout.fillWidth: true
            text: dlg.rootPath
            placeholderText: qsTr("/path/to/scan")
            onTextEdited: dlg.rootPath = text
        }
        PlainButton {
            visible: typeof opsCenter !== "undefined" && !!opsCenter && !opsCenter.scanningDuplicates
            text: qsTr("Scan")
            primary: true
            onClicked: {
                dlg.checkedPaths = []
                dlg.notice = ""
                opsCenter.startDuplicateScan([dlg.rootPath || places.home])
            }
        }
        PlainButton {
            visible: typeof opsCenter !== "undefined" && !!opsCenter && opsCenter.scanningDuplicates
            text: qsTr("Cancel")
            onClicked: opsCenter.cancelDuplicateScan()
        }
    }

    StashText {
        Layout.fillWidth: true
        size: 12
        color: theme.secondaryForeground
        text: typeof opsCenter !== "undefined" && opsCenter
            ? (opsCenter.duplicateStatus || qsTr("Confirms exact SHA-256 equality and distinguishes hard links."))
                + (opsCenter.duplicateWastedBytes > 0 ? (" · " + qsTr("%1 reclaimable").arg(Format.size(opsCenter.duplicateWastedBytes))) : "")
            : ""
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(320 * theme.textScale)
        color: Qt.alpha(theme.foreground, 0.03)
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        radius: Math.min(6, theme.radius)
        clip: true

        ListView {
            id: groupList
            anchors.fill: parent
            anchors.margins: 6
            spacing: 8
            clip: true
            model: typeof opsCenter !== "undefined" && opsCenter ? opsCenter.duplicateGroups : []
            ScrollBar.vertical: StashScrollBar { }
            delegate: Rectangle {
                id: gCard
                required property var modelData
                width: groupList.width
                implicitHeight: gCol.implicitHeight + 14
                radius: Math.min(5, theme.radius)
                color: theme.background
                border.width: 1
                border.color: Qt.alpha(theme.foreground, 0.12)
                ColumnLayout {
                    id: gCol
                    anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 7
                    spacing: 3
                    StashText {
                        size: 11
                        font.weight: Font.DemiBold
                        color: theme.accent
                        text: qsTr("%1 · %2 separate copy(s)").arg(Format.size(gCard.modelData.size)).arg(gCard.modelData.separateCopies)
                    }
                    Repeater {
                        model: gCard.modelData.items
                        RowLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            spacing: 6
                            StashCheckBox {
                                checked: dlg.checkedPaths.indexOf(modelData.path) >= 0
                                onToggled: dlg.toggleCopy(gCard.modelData, modelData.path)
                            }
                            StashText {
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                                size: 12
                                color: theme.foreground
                                text: modelData.path
                            }
                            StashText {
                                visible: modelData.hardLink === true
                                size: 11
                                color: theme.cyan
                                text: qsTr("Hard link")
                            }
                        }
                    }
                }
            }
        }
    }

    StashText {
        visible: dlg.notice.length > 0
        Layout.fillWidth: true
        size: 12
        color: theme.yellow
        text: dlg.notice
    }

    actions: [
        PlainButton {
            text: qsTr("Move Selected to Trash")
            destructive: true
            enabled: dlg.checkedPaths.length > 0 && !!dlg.host && !!dlg.host.activePane
            onClicked: {
                dlg.host.activePane.paneFileOps.trash(dlg.checkedPaths)
                dlg.checkedPaths = []
                dlg.notice = qsTr("Moved selected duplicate(s) to Trash.")
                opsCenter.startDuplicateScan([dlg.rootPath || places.home])
            }
        },
        PlainButton { text: qsTr("Close"); primary: true; onClicked: dlg.close() }
    ]
}
