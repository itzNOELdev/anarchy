import QtQuick
import QtQuick.Layouts

// Renaming (F2), and naming a new folder (Ctrl+Shift+N): the name with
// everything but its extension selected (or the whole suggested name for a
// new folder), so typing replaces it right away. Enter renames or creates,
// Escape leaves disk and undo history untouched; a clash with an existing
// name is said here, never overwritten.
StashDialog {
    id: dialog

    property var item: null
    property string folder: ""
    property bool document: false
    property string templateName: ""
    property string problem: ""
    readonly property bool creating: folder.length > 0

    title: document ? qsTr("New Document") : creating ? qsTr("New Folder") : qsTr("Rename")
    onScrimClicked: close()

    function open(target) {
        document = false
        problem = ""
        folder = ""
        item = target
        up = true
        // From the path: in search results the name is the path from where
        // the search started ("sub/x.txt").
        const name = target.path.slice(target.path.lastIndexOf("/") + 1)
        field.text = name
        const dot = fileOps.extensionStart(name, target.isDir)
        field.forceActiveFocus()
        field.select(0, dot > 0 ? dot : name.length)
    }
    function openNewFolder(where) {
        document = false
        problem = ""
        item = null
        folder = where
        up = true
        field.text = fileOps.suggestNewFolderName(where)
        field.forceActiveFocus()
        field.selectAll()
    }
    function openDocument(where, source) {
        problem = ""
        document = true
        item = null
        folder = where
        templateName = source
        field.text = source ? source.slice(source.lastIndexOf("/") + 1) : qsTr("Untitled")
        up = true
        field.forceActiveFocus()
        const dot = fileOps.extensionStart(field.text, false)
        field.select(0, dot > 0 ? dot : field.length)
    }
    function close() { up = false }
    function submit() {
        problem = document ? fileOps.createDocument(folder, field.text, templateName)
                : creating ? fileOps.createFolder(folder, field.text)
                           : fileOps.rename(item.path, field.text)
        if (problem.length > 0)
            return
        close()
    }

    // On the dialog, not the field, so Escape still cancels after Tab has
    // moved the keyboard to a button.
    Keys.onEscapePressed: dialog.close()

    PlainField {
        id: field
        Layout.fillWidth: true
        onAccepted: dialog.submit()
    }
    // Aligned explicitly, so that it's mirrored: a problem that starts with
    // a file name would otherwise follow the name's script.
    StashText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        visible: dialog.problem.length > 0
        text: dialog.problem
        color: theme.red
        wrapMode: Text.Wrap
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: dialog.document ? qsTr("Create") : dialog.creating ? qsTr("New Folder") : qsTr("Rename")
            primary: true
            onClicked: dialog.submit()
        }
    ]
}
