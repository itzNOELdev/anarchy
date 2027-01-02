import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Other Application… from an item's Open With menu: any app installed that
// takes a file or a folder, not only those that say they can open its type.
// The type's own apps come first, the default on top, and a typed query
// narrows the list by name; Enter opens the picked one, Escape leaves it
// alone.
StashDialog {
    id: dialog

    // The file to open, and its type when the menu knew it.
    property string path: ""
    // {id, name, icon, isDefault}, the type's apps first, then the rest by name.
    property var apps: []
    function appIconSource(icon) {
        if (!icon)
            return ""
        if (icon.startsWith("/"))
            return "file://" + encodeURI(icon)
        return "image://native-icon/" + theme.iconRevision + "/" + icon
    }
    property int current: 0
    readonly property int rowHeight: Math.round(34 * theme.textScale)
    readonly property var shown: {
        const q = field.text.trim().toLocaleLowerCase()
        return q.length === 0 ? apps : apps.filter(app => app.name.toLocaleLowerCase().includes(q))
    }
    readonly property var picked: current >= 0 && current < shown.length ? shown[current] : null

    title: qsTr("Open With")
    onScrimClicked: close()

    function open(target, knownMime) {
        path = target
        apps = fileOps.allApps(target, knownMime || "")
        field.text = ""
        current = 0
        up = true
        field.forceActiveFocus()
    }
    function close() { up = false }
    // The keys step the list without leaving the field, so typing narrows it
    // as the cursor moves. Not `step`, which StashDialog keeps for Tab.
    function moveSelection(by) {
        if (shown.length === 0)
            return
        current = Math.max(0, Math.min(shown.length - 1, current + by))
    }
    function choose() {
        if (!picked)
            return
        const target = path
        const id = picked.id
        close()
        fileOps.openWith(target, id)
    }

    Keys.onEscapePressed: dialog.close()

    StashText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        text: dialog.path.slice(dialog.path.lastIndexOf("/") + 1)
        color: theme.secondaryForeground
        elide: Text.ElideRight
    }
    PlainField {
        id: field
        Layout.fillWidth: true
        placeholderText: qsTr("Search applications")
        // A query that leaves fewer apps than the cursor was on picks the first.
        onTextChanged: dialog.current = 0
        onAccepted: dialog.choose()
        Keys.onDownPressed: dialog.moveSelection(1)
        Keys.onUpPressed: dialog.moveSelection(-1)
    }
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(5, dialog.shown.length) * dialog.rowHeight
        visible: dialog.shown.length > 0
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 0
        model: dialog.shown
        currentIndex: dialog.current
        ScrollBar.vertical: StashScrollBar { }
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: list.width
            height: dialog.rowHeight
            radius: Math.min(4, theme.radius)
            color: index === dialog.current ? Qt.alpha(theme.accent, 0.18) : "transparent"
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 12
                spacing: 10
                Item {
                    readonly property int iconPx: Math.round(20 * theme.textScale)
                    implicitWidth: iconPx
                    implicitHeight: iconPx
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        id: appIconImg
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        sourceSize: Qt.size(parent.iconPx * 2, parent.iconPx * 2)
                        source: dialog.appIconSource(modelData.icon || "")
                        visible: status === Image.Ready
                    }
                    Glyph {
                        anchors.centerIn: parent
                        visible: appIconImg.status !== Image.Ready
                        name: "executable"
                        size: 16
                        color: theme.secondaryForeground
                    }
                }
                StashText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.isDefault ? qsTr("%1 (default)").arg(modelData.name) : modelData.name
                    color: index === dialog.current ? theme.brightForeground : theme.foreground
                    elide: Text.ElideRight
                }
            }
            // A click picks without taking the keyboard from the field, so
            // typing still narrows the list; a double click opens at once.
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    dialog.current = index
                    field.forceActiveFocus()
                }
                onDoubleClicked: {
                    dialog.current = index
                    dialog.choose()
                }
            }
        }
    }
    StashText {
        Layout.fillWidth: true
        visible: dialog.shown.length === 0
        text: qsTr("No applications found.")
        color: theme.secondaryForeground
        horizontalAlignment: Text.AlignHCenter
    }
    actions: [
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Cancel")
            onClicked: dialog.close()
        },
        PlainButton {
            width: Math.min(implicitWidth, dialog.actionsWidth)
            text: qsTr("Open")
            primary: true
            enabled: dialog.picked !== null
            opacity: enabled ? 1 : 0.45
            onClicked: dialog.choose()
        }
    ]
}
