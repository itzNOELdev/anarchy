import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import "Format.js" as Format

StashDialog {
    id: dialog
    title: qsTr("LocalSend")
    cardWidth: 600
    spacing: 12
    readonly property var service: backend.nearby
    property var paths: []
    property var devices: []
    property var offer: null
    property string aliasName
    property string device
    property string status
    property bool busy
    property bool needsPin
    property real progress

    function open(files) {
        paths = files
        devices = []
        offer = null
        busy = needsPin = false
        aliasName = ""
        status = qsTr("Starting LocalSend…")
        up = true
        service.start()
    }
    function send(id, code) {
        device = id
        needsPin = false
        pin.clear()
        busy = true
        service.command({send: id, paths: paths, pin: code})
    }
    function close() {
        if (offer) service.command({accept: false, request: offer.id})
        service.stop()
        up = false
        pin.clear()
    }
    onToggled: if (up) forceActiveFocus()
    onScrimClicked: if (!busy && !offer) close()
    Shortcut { sequence: "Escape"; enabled: dialog.up; onActivated: dialog.close() }
    Connections {
        target: dialog.service
        function onEventReceived(event) {
            if (event.offline) {
                dialog.aliasName = ""
                dialog.devices = []
                dialog.offer = null
                dialog.busy = dialog.needsPin = false
            }
            if (event.alias !== undefined) dialog.aliasName = event.alias
            if (event.peers !== undefined) dialog.devices = event.peers
            if (event.busy !== undefined) dialog.busy = event.busy
            if (event.status !== undefined) dialog.status = event.status
            if (event.progress !== undefined) dialog.progress = event.progress
            if (event.offer !== undefined) {
                dialog.offer = event.offer
                dialog.needsPin = false
                dialog.forceActiveFocus()
            }
            if (event.pin) {
                dialog.needsPin = true
                pin.forceActiveFocus()
            }
        }
    }
    component Note: StashText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.secondaryForeground
    }
    Note {
        visible: !!dialog.aliasName
        text: qsTr("Visible as %1 while this dialog is open.").arg(dialog.aliasName)
    }
    Note {
        visible: !!dialog.offer
        color: theme.foreground
        text: dialog.offer ? qsTr("%1 (%2) wants to send %3 to Downloads.")
            .arg(dialog.offer.alias).arg(dialog.offer.ip).arg(Format.size(dialog.offer.size)) : ""
    }
    Note {
        visible: !!dialog.offer
        text: dialog.offer ? dialog.offer.names.join("\n") : ""
        color: theme.accent
    }
    Note {
        visible: !dialog.offer && !!dialog.paths.length
        color: theme.foreground
        text: dialog.paths.length === 1 ? qsTr("Send %1").arg(dialog.paths[0].split("/").pop())
                                        : qsTr("Send %n items", "", dialog.paths.length)
    }
    Note {
        visible: !dialog.offer
        text: dialog.status || (dialog.devices.length ? qsTr("Nearby devices") : qsTr("Looking for nearby devices…"))
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 5
        visible: dialog.busy
        color: Qt.alpha(theme.foreground, 0.12)
        Rectangle { height: parent.height; width: parent.width * dialog.progress; color: theme.accent }
    }
    PlainField {
        id: pin
        Layout.fillWidth: true
        visible: dialog.needsPin
        placeholderText: qsTr("PIN")
        echoMode: TextInput.Password
        onAccepted: if (text) dialog.send(dialog.device, text)
    }
    Repeater {
        model: dialog.offer || dialog.busy || dialog.needsPin ? [] : dialog.devices
        PlainButton {
            required property var modelData
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            text: modelData.alias + "  ·  " + modelData.ip
            enabled: !!dialog.paths.length
            onClicked: dialog.send(modelData.id, "")
        }
    }
    Note {
        visible: !dialog.offer && !dialog.busy && !dialog.needsPin && !!dialog.aliasName
        text: !dialog.paths.length
            ? qsTr("Ready to receive into %1. Use trusted local networks only. To send files, select them and choose Share → LocalSend.").arg(dialog.service.downloads())
            : qsTr("Choose a device on a trusted local network. Keep LocalSend open with encryption enabled on the other device.")
    }
    RowLayout {
        visible: !dialog.offer && !dialog.busy && !dialog.needsPin
        Layout.fillWidth: true
        spacing: 6
        PlainField {
            id: aliasField
            Layout.fillWidth: true
            placeholderText: qsTr("Device alias (default: hostname)")
            text: dialog.service.customAlias
            onEditingFinished: dialog.service.customAlias = text
        }
        PlainButton {
            text: qsTr("Receive Folder…")
            onClicked: recvPicker.open()
        }
        PlainButton {
            text: qsTr("External App")
            onClicked: dialog.service.openExternalApp()
        }
    }
    FolderDialog {
        id: recvPicker
        title: qsTr("Choose LocalSend Receive Folder")
        onAccepted: {
            const p = decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, ""))
            if (p) dialog.service.receiveDir = p
        }
    }
    actions: [
        PlainButton {
            visible: !dialog.offer && !dialog.busy && !dialog.needsPin
            text: qsTr("Downloads")
            onClicked: { dialog.close(); backend.navigate(dialog.service.downloads()) }
        },
        PlainButton {
            visible: !!dialog.aliasName && !dialog.offer && !dialog.busy && !dialog.needsPin
            text: qsTr("Refresh")
            onClicked: dialog.service.command({refresh: true})
        },
        PlainButton {
            visible: !dialog.offer
            text: dialog.busy ? qsTr("Cancel transfer") : qsTr("Close")
            onClicked: dialog.busy ? dialog.service.command({cancel: true}) : dialog.close()
        },
        PlainButton {
            visible: dialog.needsPin
            enabled: !!pin.text
            text: qsTr("Send")
            primary: true
            onClicked: dialog.send(dialog.device, pin.text)
        },
        PlainButton {
            visible: !!dialog.offer
            text: qsTr("Decline")
            onClicked: dialog.service.command({accept: false, request: dialog.offer.id})
        },
        PlainButton {
            visible: !!dialog.offer
            text: qsTr("Accept")
            primary: true
            onClicked: dialog.service.command({accept: true, request: dialog.offer.id})
        }
    ]
}
