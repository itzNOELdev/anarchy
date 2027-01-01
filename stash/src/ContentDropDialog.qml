import QtQuick
import QtQuick.Layouts

// Safe filename prompt for non-file content drops (images, plain text, links)
// (Phase 8.6). Never fetches dropped remote URLs or creates executable launchers.
StashDialog {
    id: dialog

    property string folder: ""
    property string dropKind: "" // "image", "text", "link"
    property var payload: null
    property string problem: ""

    cardWidth: 460
    onScrimClicked: close()

    function openDrop(targetFolder, kind, suggestedName, data) {
        folder = targetFolder
        dropKind = kind
        payload = data
        problem = ""
        title = kind === "image" ? qsTr("Save Image as PNG")
              : kind === "link" ? qsTr("Save Link")
              : qsTr("Save Text as Document")
        nameField.text = fileOps.safeDropName(suggestedName, kind === "image" ? ".png" : kind === "link" ? ".url" : ".txt")
        up = true
        nameField.forceActiveFocus()
        const dot = fileOps.extensionStart(nameField.text, false)
        nameField.select(0, dot > 0 ? dot : nameField.text.length)
    }

    function close() {
        up = false
        payload = null
        problem = ""
    }

    function submit() {
        if (dropKind === "image")
            problem = fileOps.saveDroppedImage(folder, nameField.text, payload)
        else if (dropKind === "link")
            problem = fileOps.saveDroppedLink(folder, nameField.text, String(payload || ""))
        else
            problem = fileOps.saveDroppedText(folder, nameField.text, String(payload || ""))
        if (!problem)
            close()
    }

    Keys.onEscapePressed: dialog.close()

    StashText {
        Layout.fillWidth: true
        size: 12
        color: theme.secondaryForeground
        elide: Text.ElideMiddle
        text: qsTr("Save into: %1").arg(dialog.folder)
    }
    PlainField {
        id: nameField
        Layout.fillWidth: true
        placeholderText: qsTr("File name")
        onAccepted: dialog.submit()
    }
    StashText {
        visible: dialog.problem.length > 0
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.red
        text: dialog.problem
    }
    actions: [
        PlainButton {
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            text: qsTr("Save")
            primary: true
            onClicked: dialog.submit()
        }
    ]
}
