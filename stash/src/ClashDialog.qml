import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Asks what to do when a name is already taken where files are going,
// before anything is copied or moved: replace what's there (it goes to the
// trash, so undo can bring it back), merge a folder into the folder, skip
// it, or keep both, the new one under a "(copy)" name. Keep Both is the
// default; Escape or a click outside cancels the whole operation.
StashDialog {
    id: dialog

    // The last one stays while the dialog fades out.
    property var clash: ({})
    Binding on clash { value: fileOps.clash; when: !!fileOps.clash.name; restoreMode: Binding.RestoreNone }
    readonly property bool merge: clash.merge === true
    readonly property int others: clash.others || 0

    title: qsTr("“%1” already exists in %2.").arg(clash.name || "").arg(clash.folder || "")
    up: !!fileOps.clash.name
    onScrimClicked: fileOps.dropClash()
    // Each clash starts on Keep Both; "for the others" is asked afresh for
    // each operation.
    function reset() {
        forAll.checked = false
        if (up)
            keepBoth.forceActiveFocus()
    }

    onClashChanged: if (up) keepBoth.forceActiveFocus()
    onToggled: reset()

    function answer(choice) {
        fileOps.answerClash(choice, forAll.checked && others > 0)
    }

    Keys.onEscapePressed: fileOps.dropClash()

    StashText {
        Layout.fillWidth: true
        text: dialog.merge ? qsTr("Merging adds what's in this folder to the one there. What has the same name inside is replaced, and the replaced items go to the trash.")
                           : qsTr("Replacing moves the one there now to the trash.")
        color: theme.foreground
        wrapMode: Text.Wrap
    }

    // Side-by-side source vs destination summary (Phase 13.4).
    RowLayout {
        visible: !!dialog.clash.sourcePath && !!dialog.clash.destPath
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: srcCol.implicitHeight + 16
            radius: Math.min(6, theme.radius)
            color: Qt.alpha(theme.accent, 0.08)
            border.width: 1
            border.color: Qt.alpha(theme.accent, 0.25)
            Column {
                id: srcCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                spacing: 2
                StashText { size: 11; font.weight: Font.DemiBold; color: theme.accent; text: qsTr("Incoming (Source)") }
                StashText { width: parent.width; size: 11; elide: Text.ElideMiddle; color: theme.foreground; text: dialog.clash.sourcePath || "" }
                StashText { size: 11; color: theme.secondaryForeground; text: dialog.clash.sourceIsDir ? qsTr("Folder") : (dialog.clash.sourceSize >= 0 ? (dialog.clash.sourceSize + " B") : qsTr("Unknown size")) }
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: dstCol.implicitHeight + 16
            radius: Math.min(6, theme.radius)
            color: Qt.alpha(theme.foreground, 0.04)
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.14)
            Column {
                id: dstCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8
                spacing: 2
                StashText { size: 11; font.weight: Font.DemiBold; color: theme.brightForeground; text: qsTr("Existing (Destination)") }
                StashText { width: parent.width; size: 11; elide: Text.ElideMiddle; color: theme.foreground; text: dialog.clash.destPath || "" }
                StashText { size: 11; color: theme.secondaryForeground; text: dialog.clash.destIsDir ? qsTr("Folder") : (dialog.clash.destSize >= 0 ? (dialog.clash.destSize + " B") : qsTr("Unknown size")) }
            }
        }
    }

    StashCheckBox {
        id: forAll
        visible: dialog.others > 0
        Layout.fillWidth: true
        text: qsTr("Do this for the other %Ln clashes", "", dialog.others)
    }

    actions: [
        PlainButton {
            id: replace
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.merge ? qsTr("Merge") : qsTr("Replace")
            onClicked: dialog.answer("replace")
            KeyNavigation.right: skip
        },
        PlainButton {
            id: skip
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Skip")
            onClicked: dialog.answer("skip")
            KeyNavigation.left: replace
            KeyNavigation.right: keepBoth
        },
        PlainButton {
            id: keepBoth
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Keep Both")
            primary: true
            onClicked: dialog.answer("both")
            KeyNavigation.left: skip
        }
    ]
}
