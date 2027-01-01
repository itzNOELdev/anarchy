import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Create or edit a Smart Folder rule (name, query, root, sort — Phase 10.8).
// Stores rule definitions only, never duplicate file lists.
StashDialog {
    id: dlg

    property var host: ApplicationWindow.window
    property string editingId: ""
    property string nameDraft: ""
    property string queryDraft: ""
    property string rootDraft: ""
    property string sortDraft: "modified"
    property string notice: ""

    title: editingId.length > 0 ? qsTr("Edit Smart Folder") : qsTr("New Smart Folder")
    cardWidth: 500
    onScrimClicked: close()

    function openNew(defaultRoot, defaultQuery) {
        editingId = ""
        nameDraft = ""
        queryDraft = defaultQuery || ""
        rootDraft = defaultRoot || places.home
        sortDraft = "modified"
        notice = ""
        up = true
        nameInput.forceActiveFocus()
    }

    function openEdit(item) {
        if (!item) return
        editingId = item.id || ""
        nameDraft = item.name || ""
        queryDraft = item.query || ""
        rootDraft = (item.roots && item.roots.length > 0) ? item.roots[0] : places.home
        sortDraft = item.sort || "modified"
        notice = ""
        up = true
        nameInput.forceActiveFocus()
    }

    function close() {
        up = false
        if (host && host.activePane)
            host.activePane.focusView()
    }

    function save() {
        if (typeof smartFolders === "undefined" || !smartFolders)
            return
        const n = nameDraft.trim()
        const q = queryDraft.trim()
        const r = rootDraft.trim() || places.home
        if (n.length === 0) {
            notice = qsTr("Enter a name for this smart folder.")
            return
        }
        if (editingId.length > 0)
            smartFolders.update(editingId, n, q, [r], sortDraft)
        else
            smartFolders.create(n, q, [r], sortDraft)
        close()
    }

    Keys.onEscapePressed: dlg.close()

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        StashText { text: qsTr("Name"); size: 12; color: theme.secondaryForeground }
        PlainField {
            id: nameInput
            Layout.fillWidth: true
            placeholderText: qsTr("e.g. Project PDFs")
            text: dlg.nameDraft
            onTextEdited: dlg.nameDraft = text
        }
        StashText { text: qsTr("Query"); size: 12; color: theme.secondaryForeground }
        PlainField {
            Layout.fillWidth: true
            placeholderText: qsTr("e.g. ext:pdf size:>1MB tag:Work")
            text: dlg.queryDraft
            onTextEdited: dlg.queryDraft = text
        }
        StashText { text: qsTr("Search root"); size: 12; color: theme.secondaryForeground }
        PlainField {
            Layout.fillWidth: true
            placeholderText: places.home
            text: dlg.rootDraft
            onTextEdited: dlg.rootDraft = text
        }
        RowLayout {
            Layout.fillWidth: true
            StashText { Layout.fillWidth: true; text: qsTr("Sort order"); color: theme.foreground }
            ComboBox {
                Layout.preferredWidth: Math.round(180 * theme.textScale)
                model: ["modified", "name", "size", "kind", "oldest"]
                currentIndex: Math.max(0, model.indexOf(dlg.sortDraft))
                onActivated: dlg.sortDraft = currentText
            }
        }
        StashText {
            visible: dlg.notice.length > 0
            Layout.fillWidth: true
            size: 12
            color: theme.red
            text: dlg.notice
        }
        StashText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            wrapMode: Text.Wrap
            size: 12
            color: theme.secondaryForeground
            text: qsTr("Smart folders save rules only and never copy or move files.")
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        PlainButton { text: qsTr("Cancel"); onClicked: dlg.close() }
        PlainButton {
            text: dlg.editingId.length > 0 ? qsTr("Save") : qsTr("Create")
            primary: true
            onClicked: dlg.save()
        }
    }
}
