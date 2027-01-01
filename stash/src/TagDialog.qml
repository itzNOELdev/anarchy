import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Manage local tag definitions: create, rename, recolor (7 theme-aware colors),
// merge, delete, and opt in to portable user.xdg.tags xattr writes (Phase 10.6–10.7).
StashDialog {
    id: dlg

    property var host: ApplicationWindow.window
    property string newName: ""
    property string newColor: "blue"
    property string selectedTagId: ""
    property string mergeTargetId: ""
    property string notice: ""
    readonly property var palette: ["red", "orange", "yellow", "green", "cyan", "blue", "magenta"]

    title: qsTr("Manage Tags")
    cardWidth: 580
    onScrimClicked: close()

    function colorHex(name) {
        switch (name) {
        case "red": return theme.red
        case "orange": return "#d9822b"
        case "yellow": return theme.yellow
        case "green": return theme.green
        case "cyan": return theme.cyan
        case "magenta": return theme.magenta
        default: return theme.accent
        }
    }

    function openTags() {
        newName = ""
        notice = ""
        selectedTagId = ""
        mergeTargetId = ""
        up = true
        nameInput.forceActiveFocus()
    }

    function close() {
        up = false
        if (host && host.activePane)
            host.activePane.focusView()
    }

    Keys.onEscapePressed: dlg.close()

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        PlainField {
            id: nameInput
            Layout.fillWidth: true
            placeholderText: qsTr("New tag name…")
            text: dlg.newName
            onTextEdited: dlg.newName = text
            onAccepted: createBtn.clicked()
        }
        ComboBox {
            Layout.preferredWidth: Math.round(120 * theme.textScale)
            model: dlg.palette
            currentIndex: Math.max(0, dlg.palette.indexOf(dlg.newColor))
            onActivated: dlg.newColor = currentText
        }
        PlainButton {
            id: createBtn
            text: qsTr("Add")
            primary: true
            enabled: dlg.newName.trim().length > 0 && typeof tagStore !== "undefined" && !!tagStore
            onClicked: {
                const id = tagStore.createTag(dlg.newName.trim(), dlg.newColor)
                if (id) {
                    dlg.notice = qsTr("Created tag “%1”.").arg(dlg.newName.trim())
                    dlg.newName = ""
                } else {
                    dlg.notice = qsTr("Tag name already exists or is empty.")
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(240 * theme.textScale)
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        radius: Math.min(4, theme.radius)

        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            model: typeof tagStore !== "undefined" && tagStore ? tagStore.tags : []
            delegate: RowLayout {
                required property var modelData
                width: list.width
                height: Math.round(36 * theme.textScale)
                spacing: 8

                Rectangle {
                    Layout.leftMargin: 8
                    implicitWidth: 12
                    implicitHeight: 12
                    radius: 6
                    color: dlg.colorHex(modelData.color)
                }
                PlainField {
                    Layout.fillWidth: true
                    text: modelData.name
                    onAccepted: {
                        const trimmed = text.trim()
                        if (trimmed.length > 0 && trimmed !== modelData.name) {
                            tagStore.renameTag(modelData.id, trimmed)
                            dlg.notice = qsTr("Renamed tag to “%1”.").arg(trimmed)
                        }
                    }
                }
                ComboBox {
                    Layout.preferredWidth: Math.round(108 * theme.textScale)
                    model: dlg.palette
                    currentIndex: Math.max(0, dlg.palette.indexOf(modelData.color))
                    onActivated: tagStore.recolorTag(modelData.id, currentText)
                }
                PlainButton {
                    text: qsTr("Delete")
                    destructive: true
                    onClicked: {
                        tagStore.deleteTag(modelData.id)
                        dlg.notice = qsTr("Removed tag “%1” (files untouched).").arg(modelData.name)
                    }
                }
            }
        }
    }

    // Merge one tag into another without touching files (Phase 10.6).
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: typeof tagStore !== "undefined" && !!tagStore && tagStore.tags.length >= 2
        StashText { text: qsTr("Merge"); size: 12; color: theme.secondaryForeground }
        ComboBox {
            id: mergeFrom
            Layout.fillWidth: true
            model: typeof tagStore !== "undefined" && tagStore ? tagStore.tags : []
            textRole: "name"
            valueRole: "id"
        }
        StashText { text: qsTr("into"); size: 12; color: theme.secondaryForeground }
        ComboBox {
            id: mergeInto
            Layout.fillWidth: true
            model: typeof tagStore !== "undefined" && tagStore ? tagStore.tags : []
            textRole: "name"
            valueRole: "id"
            currentIndex: model.length > 1 ? 1 : 0
        }
        PlainButton {
            text: qsTr("Merge")
            enabled: mergeFrom.currentValue !== mergeInto.currentValue && !!mergeFrom.currentValue && !!mergeInto.currentValue
            onClicked: {
                if (tagStore.mergeTags(mergeFrom.currentValue, mergeInto.currentValue))
                    dlg.notice = qsTr("Merged tags (files untouched).")
            }
        }
    }

    StashCheckBox {
        text: qsTr("Also write user.xdg.tags extended attributes (opt-in)")
        checked: typeof tagStore !== "undefined" && !!tagStore && tagStore.writeXattr
        onToggled: if (typeof tagStore !== "undefined" && tagStore) tagStore.writeXattr = checked
    }

    StashText {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        wrapMode: Text.Wrap
        size: 12
        color: theme.secondaryForeground
        text: dlg.notice.length > 0 ? dlg.notice : qsTr("Tags track files by device and inode so replaced files never inherit stale tags.")
    }

    RowLayout {
        Layout.fillWidth: true
        PlainButton {
            text: qsTr("Undo Last Tag Change")
            enabled: typeof tagStore !== "undefined" && !!tagStore && tagStore.canUndo
            onClicked: {
                if (tagStore.undoLast())
                    dlg.notice = qsTr("Undid last tag change.")
            }
        }
        Item { Layout.fillWidth: true }
        PlainButton {
            text: qsTr("Done")
            primary: true
            onClicked: dlg.close()
        }
    }
}
