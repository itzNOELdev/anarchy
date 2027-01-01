import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

StashDialog {
    id: dialog
    title: qsTr("Connect to a server")
    cardWidth: 640
    spacing: 12
    property string problem
    property var saved: []
    property var mounted: []
    property bool disconnecting: false

    function open() {
        saved = backend.savedServers()
        mounted = backend.mounter.connections()
        problem = ""
        up = true
    }
    function connectTo(value) {
        problem = backend.serverProblem(value)
        if (problem) return
        if (backend.mounter.busy()) {
            problem = qsTr("A connection is already in progress.")
            return
        }
        up = false
        backend.goTyped(value)
    }
    function save(value, add) {
        problem = backend.saveServer(value, add)
        saved = backend.savedServers()
    }
    onToggled: {
        if (up)
            address.forceActiveFocus()
        else
            address.clear()
    }
    onScrimClicked: up = false
    Shortcut { sequence: "Escape"; enabled: dialog.up; onActivated: dialog.up = false }
    Connections {
        target: backend.mounter
        function onDisconnected(error) {
            dialog.problem = error
            dialog.disconnecting = false
            dialog.mounted = backend.mounter.connections()
        }
    }
    PlainField {
        id: address
        Layout.fillWidth: true
        placeholderText: qsTr("smb://server/share or sftp://user@host")
        onAccepted: dialog.connectTo(text)
        onTextEdited: dialog.problem = ""
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: ["SMB", "SFTP", "DAVS", "DAV", "NFS", "FTP", "FTPS"]
            PlainButton {
                required property string modelData
                text: modelData
                leftPadding: 10
                rightPadding: 10
                implicitWidth: Math.ceil(implicitContentWidth) + 24
                primary: address.text.toUpperCase().startsWith(modelData + "://")
                onClicked: {
                    address.text = modelData.toLowerCase() + "://" + address.text.replace(/^[a-z]+:\/\//i, "")
                    address.forceActiveFocus()
                    address.cursorPosition = address.text.length
                }
            }
        }
    }
    StashText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: dialog.problem ? theme.red : theme.secondaryForeground
        text: dialog.problem || qsTr("Use SMB for Windows shares or DAVS for secure WebDAV. Enter passwords only when prompted.")
    }
    component Heading: StashText {
        Layout.fillWidth: true
        color: theme.accent
        font.bold: true
    }
    Heading { visible: dialog.mounted.length > 0; text: qsTr("Connected") }
    Repeater {
        model: dialog.mounted
        RowLayout {
            id: share
            required property var modelData
            Layout.fillWidth: true
            PlainButton {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: share.modelData.name
                onClicked: { dialog.up = false; backend.navigate(share.modelData.path) }
            }
            PlainButton {
                text: qsTr("Disconnect")
                enabled: share.modelData.removable && !dialog.disconnecting
                onClicked: {
                    dialog.disconnecting = true
                    places.leave(share.modelData.path)
                    backend.mounter.disconnectShare(share.modelData.path)
                }
            }
        }
    }
    Heading { visible: dialog.saved.length > 0; text: qsTr("Saved servers") }
    Repeater {
        model: dialog.saved
        RowLayout {
            id: bookmark
            required property string modelData
            Layout.fillWidth: true
            PlainButton {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: bookmark.modelData
                onClicked: dialog.connectTo(bookmark.modelData)
            }
            PlainButton {
                text: qsTr("Forget")
                onClicked: dialog.save(bookmark.modelData, false)
            }
        }
    }
    actions: [
        PlainButton { text: qsTr("Cancel"); onClicked: dialog.up = false },
        PlainButton { text: qsTr("Save"); enabled: !!address.text.trim(); onClicked: dialog.save(address.text, true) },
        PlainButton { text: qsTr("Connect"); primary: true; enabled: !!address.text.trim(); onClicked: dialog.connectTo(address.text) }
    ]
}
