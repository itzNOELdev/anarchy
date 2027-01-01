import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

StashDialog {
    id: dialog
    property var items: []
    property var excludedPaths: []
    property bool useRegex: false
    property string caseMode: "none"
    property string problem
    readonly property var plan: fileOps.renamePlanAdvanced(items, pattern.text, find.text, replacement.text,
                                                           Number(start.text), Math.max(1, Number(stepField.text) || 1),
                                                           useRegex, caseMode, excludedPaths)
    readonly property bool ready: start.acceptableInput && plan.changes > 0 && !plan.problem
    title: qsTr("Rename %Ln items", "", items.length)
    cardWidth: 660
    onScrimClicked: close()
    Keys.onEscapePressed: close()
    function close() { up = false }
    function open(selection) {
        items = selection
        excludedPaths = []
        useRegex = false
        caseMode = "none"
        pattern.text = "{name}"
        start.text = "1"
        stepField.text = "1"
        find.clear()
        replacement.clear()
        problem = ""
        up = true
        pattern.forceActiveFocus()
        pattern.cursorPosition = pattern.length
    }
    function submit() {
        if (!ready) return
        problem = fileOps.renameManyAdvanced(items, pattern.text, find.text, replacement.text,
                                             Number(start.text), Math.max(1, Number(stepField.text) || 1),
                                             useRegex, caseMode, excludedPaths)
        if (!problem) close()
    }
    onPlanChanged: problem = ""
    RowLayout {
        Layout.fillWidth: true
        PlainField {
            id: find
            Layout.fillWidth: true
            placeholderText: dialog.useRegex ? qsTr("Regex pattern") : qsTr("Find in names")
            onAccepted: dialog.submit()
        }
        PlainField {
            id: replacement
            Layout.fillWidth: true
            placeholderText: qsTr("Replace with")
            onAccepted: dialog.submit()
        }
        StashCheckBox {
            text: qsTr("Regex")
            checked: dialog.useRegex
            onToggled: dialog.useRegex = checked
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
        StashText { text: qsTr("Start"); color: theme.foreground }
        PlainField {
            id: start
            Layout.preferredWidth: 64
            validator: IntValidator { bottom: 0; top: 999999 }
            onAccepted: dialog.submit()
        }
        StashText { text: qsTr("Step"); color: theme.foreground }
        PlainField {
            id: stepField
            Layout.preferredWidth: 56
            validator: IntValidator { bottom: 1; top: 999 }
            onAccepted: dialog.submit()
        }
        ComboBox {
            Layout.preferredWidth: Math.round(112 * theme.textScale)
            model: [
                { id: "none", label: qsTr("Keep case") },
                { id: "lower", label: qsTr("lowercase") },
                { id: "upper", label: qsTr("UPPERCASE") },
                { id: "title", label: qsTr("Title Case") }
            ]
            textRole: "label"
            valueRole: "id"
            currentIndex: Math.max(0, ["none", "lower", "upper", "title"].indexOf(dialog.caseMode))
            onActivated: dialog.caseMode = currentValue
        }
    }
    StashText {
        Layout.fillWidth: true
        color: theme.secondaryForeground
        wrapMode: Text.Wrap
        text: qsTr("Use {name} for the original name, {n} for a number, {date} for the modified date, and {parent} for the parent folder. Extensions stay in place.")
    }
    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 190)
        clip: true
        model: dialog.plan.rows
        ScrollBar.vertical: StashScrollBar {}
        delegate: RowLayout {
            required property var modelData
            width: ListView.view.width
            height: Math.round(30 * theme.textScale)
            StashCheckBox {
                checked: !modelData.excluded
                onToggled: {
                    const next = dialog.excludedPaths.slice()
                    const idx = next.indexOf(modelData.path)
                    if (!checked && idx < 0) next.push(modelData.path)
                    else if (checked && idx >= 0) next.splice(idx, 1)
                    dialog.excludedPaths = next
                }
            }
            StashText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.before
                color: modelData.excluded ? theme.secondaryForeground : theme.secondaryForeground
                elide: Text.ElideMiddle
            }
            StashText { text: "→"; color: theme.secondaryForeground }
            StashText {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                text: modelData.after
                color: modelData.excluded ? theme.secondaryForeground : (modelData.before === text ? theme.foreground : theme.accent)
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
