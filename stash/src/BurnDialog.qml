import QtQuick
import QtQuick.Layouts
import "Format.js" as Format

// Deliberate USB image writer confirmation dialog (Phase 14.6).
// Shows target identity, model, capacity, removable status, source size,
// ambiguous-target warnings and optional SHA-256 read-back verification.
StashDialog {
    id: dlg
    objectName: "burnDialog"

    property string imagePath: ""
    property var target: ({})
    property bool verifyAfter: true

    title: qsTr("Write Disk Image")
    edge: theme.red
    cardWidth: 500
    onScrimClicked: close()

    function openFor(path, drive) {
        imagePath = path
        target = drive || ({})
        verifyAfter = true
        up = true
        cancelBtn.forceActiveFocus()
    }
    function close() { up = false }

    Keys.onEscapePressed: dlg.close()

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 14
        rowSpacing: 5
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Image") }
        StashText { Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.brightForeground; text: dlg.imagePath.slice(dlg.imagePath.lastIndexOf("/") + 1) }
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Source Size") }
        StashText { Layout.fillWidth: true; size: 12; color: theme.foreground; text: Format.size(dlg.target.imageSize || 0) }
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Target Drive") }
        StashText { Layout.fillWidth: true; size: 12; color: theme.brightForeground; text: dlg.target.title || "" }
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Device / Model") }
        StashText { Layout.fillWidth: true; size: 12; color: theme.foreground; text: ((dlg.target.device || "") + " " + (dlg.target.model || "")).trim() }
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Capacity") }
        StashText {
            Layout.fillWidth: true; size: 12; color: theme.foreground
            text: Format.size(dlg.target.size || 0) + (dlg.target.removable ? qsTr(" · Removable") : qsTr(" · Non-removable"))
        }
        StashText { size: 12; color: theme.secondaryForeground; text: qsTr("Identity") }
        StashText { Layout.fillWidth: true; size: 11; font.family: theme.monoFamily; elide: Text.ElideMiddle; color: theme.secondaryForeground; text: dlg.target.id || qsTr("Missing") }
    }

    StashText {
        visible: !!dlg.target.ambiguous
        Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.yellow
        text: qsTr("Warning: another drive shares a similar name. Verify the device path and identity above before writing.")
    }

    StashCheckBox {
        text: qsTr("Verify written image with SHA-256 read-back")
        checked: dlg.verifyAfter
        onToggled: dlg.verifyAfter = checked
    }

    StashText {
        Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.red
        text: qsTr("Everything on %1 will be permanently overwritten. Identity is rechecked immediately before writing.").arg(dlg.target.title || "")
    }

    actions: [
        PlainButton { id: cancelBtn; text: qsTr("Cancel"); onClicked: dlg.close() },
        PlainButton {
            text: qsTr("Write Image")
            destructive: true
            enabled: !!(dlg.target.id && dlg.target.enabled)
            onClicked: {
                const img = dlg.imagePath
                const id = dlg.target.id
                const ver = dlg.verifyAfter
                dlg.close()
                fileOps.burn(img, id, ver)
            }
        }
    ]
}
