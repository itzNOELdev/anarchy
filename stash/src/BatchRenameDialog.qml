import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

StashDialog {
    id: dialog
    property var items: []
    property string problem
    readonly property var plan: fileOps.renamePlan(items, pattern.text, find.text, replacement.text, Number(start.text))
    readonly property bool ready: start.acceptableInput && plan.changes > 0 && !plan.problem
    title: qsTr("Rename %Ln items", "", items.length)
    cardWidth: 620
    onScrimClicked: close()
    Keys.onEscapePressed: close()
    function close() { up = false }
    function open(selection) {
        items = selection
        pattern.text = "{name}"
        start.text = "1"
        find.clear()
        replacement.clear()
        problem = ""
        up = true
        pattern.forceActiveFocus()
        pattern.cursorPosition = pattern.length
    }
    function submit() {
        if (!ready) return
        problem = fileOps.renameMany(items, pattern.text, find.text, replacement.text, Number(start.text))
        if (!problem) close()
    }
    onPlanChanged: problem = ""
    RowLayout {
        Layout.fillWidth: true
        PlainField {
            id: find
            Layout.fillWidth: true
            placeholderText: qsTr("Find in names")
            onAccepted: dialog.submit()
        }
        PlainField {
            id: replacement
            Layout.fillWidth: true
            placeholderText: qsTr("Replace with")
            onAccepted: dialog.submit()
        }
    }
    RowLayout {
        Layout.fillWidth: true
        PlainField {
            id: pattern
            Layout.fillWidth: true
            placeholderText: qsTr("Name pattern")
            onAccepted: dialog.submit()
        }
        StashText { text: qsTr("Start at"); color: theme.foreground }
        PlainField {
            id: start
            Layout.preferredWidth: 84
            validator: IntValidator { bottom: 0; top: 999999 }
            onAccepted: dialog.submit()
        }
    }
    StashText {
        Layout.fillWidth: true
        color: theme.secondaryForeground
        wrapMode: Text.Wrap
        text: qsTr("Use {name} for the original name, {n} for a number and {date} for the modified date. Extensions stay in place.")
    }
    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 180)
        clip: true
        model: dialog.plan.rows
        ScrollBar.vertical: StashScrollBar {}
        delegate: RowLayout {
            required property var modelData
            width: ListView.view.width
            height: Math.round(30 * theme.textScale)
            StashText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.before
                color: theme.secondaryForeground
                elide: Text.ElideMiddle
            }
            StashText { text: "→"; color: theme.secondaryForeground }
            StashText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.after
                color: modelData.before === text ? theme.foreground : theme.accent
                elide: Text.ElideMiddle
            }
        }
    }
    StashText {
        Layout.fillWidth: true
        visible: text.length > 0
        text: dialog.problem || dialog.plan.problem
        color: theme.red
        wrapMode: Text.Wrap
    }
    actions: [
        PlainButton { text: qsTr("Cancel"); onClicked: dialog.close() },
        PlainButton { text: qsTr("Rename"); primary: true; enabled: dialog.ready; onClicked: dialog.submit() }
    ]
}
