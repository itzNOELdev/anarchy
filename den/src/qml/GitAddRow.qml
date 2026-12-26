import QtQuick

// A git address to install something from, and its button. `action` is the
// backend action that takes the address.
SettingRow {
    id: row
    property string action
    property var refresh: []
    label: qsTr("From a git URL")
    busy: backend.busy.indexOf(action) >= 0

    DenField {
        id: url
        width: Math.max(ui.s(120), Math.min(Math.round(280 * ui.scale), row.controlRoom - install.width - ui.s(8)))
        placeholderText: "https://github.com/…"
        onAccepted: install.clicked()
    }
    DenButton {
        id: install
        text: qsTr("Install")
        enabled: url.text.trim().length > 0 && !row.busy
        onClicked: backend.act(row.action, [url.text.trim()], row.refresh, "appearance")
    }
    Connections {
        target: backend
        function onActionFinished(action, error) { if (action === row.action && error.length === 0) url.text = "" }
    }
}
