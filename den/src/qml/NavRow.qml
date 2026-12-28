import QtQuick

// A row that opens a page of its own, with a chevron pointing the way it
// opens in the reading direction.
SettingRow {
    id: row
    property string detail
    // Buttons of the row's own, before the chevron.
    default property alias extras: extra.data
    signal open()

    clickable: true
    onActivated: row.open()
    activeFocusOnTab: true
    Keys.onReturnPressed: row.open()
    Keys.onSpacePressed: row.open()

    Rectangle {
        parent: row
        anchors.fill: parent
        visible: row.activeFocus
        color: "transparent"
        border.color: ui.accent
        border.width: 1
        radius: theme.radius
    }

    Row {
        id: extra
        visible: children.length > 0
        spacing: row.controlSpacing
        anchors.verticalCenter: parent.verticalCenter
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        visible: row.detail.length > 0
        text: row.detail
        color: ui.muted
        font.family: ui.font
        font.pixelSize: ui.body
        textFormat: Text.PlainText
    }
    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "\u{F0142}"
        color: ui.muted
        font.family: ui.iconFont
        font.pixelSize: ui.body
        textFormat: Text.PlainText
    }
}
