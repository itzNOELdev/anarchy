import QtQuick
import QtQuick.Layouts

// What the person added of one kind (themes, icon sets, cursor sets,
// screensavers), each with a Remove button that asks first. An item is
// {name, slug, stock, current}; stock means it lies over a built-in one.
SettingsGroup {
    id: group
    property var items: []
    property string action
    property var refresh: []
    property string stockDetail
    property string stockMessage
    property string message
    // Why the one in use can't be removed; empty when it can.
    property string currentHint

    visible: items.length > 0
    Repeater {
        model: group.items
        delegate: SettingRow {
            required property var modelData
            label: modelData.name
            sublabel: modelData.stock ? group.stockDetail : qsTr("Installed by you")
            DenButton {
                readonly property bool kept: modelData.current && group.currentHint.length > 0
                text: modelData.stock ? qsTr("Remove Changes") : qsTr("Remove")
                enabled: !kept
                tooltip: kept ? group.currentHint : ""
                onClicked: { ask.target = modelData; ask.open() }
            }
        }
    }

    DenDialog {
        id: ask
        property var target: ({ name: "", slug: "", stock: false })
        title: qsTr("Remove “%1”?").arg(target.name)
        acceptText: qsTr("Remove")
        onAccepted: backend.act(group.action, [target.slug], group.refresh)
        Text {
            Layout.fillWidth: true
            text: ask.target.stock ? group.stockMessage : group.message
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
