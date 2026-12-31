import QtQuick

// When Auto changes a theme over: with the sun, or at a time of one's own.
SettingRow {
    id: row
    property string setting
    property string sun          // "sunrise" or "sunset"
    property string sunText
    property string usual        // the time offered first
    readonly property string value: backend.values[setting] || sun
    readonly property bool own: value !== "sunrise" && value !== "sunset"
    busy: backend.busy.indexOf(setting) >= 0

    DenField {
        width: ui.s(76)
        visible: row.own
        text: row.own ? row.value : ""
        horizontalAlignment: TextInput.AlignHCenter
        validator: RegularExpressionValidator { regularExpression: /([01]?\d|2[0-3]):[0-5]\d/ }
        onEditingFinished: if (row.own && text !== row.value) backend.set(row.setting, text)
        Accessible.name: row.label
    }
    ChoiceBox {
        model: [{ value: row.sun, text: row.sunText }, { value: "own", text: qsTr("At a set time") }]
        textRole: "text"
        valueRole: "value"
        currentIndex: row.own ? 1 : 0
        onActivated: {
            const picked = currentIndex
            currentIndex = Qt.binding(() => row.own ? 1 : 0)
            if ((picked === 1) !== row.own)
                backend.set(row.setting, picked === 1 ? row.usual : row.sun)
        }
        Accessible.name: row.label
    }
}
