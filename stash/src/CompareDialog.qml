import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Read-only comparison of immediate children between the two split panes (7.4.6).
StashDialog {
    id: dialog

    property string leftPath: ""
    property string rightPath: ""
    property bool recursive: false
    property bool verifyContent: false
    property var result: ({ rows: [], leftOnly: 0, rightOnly: 0, changed: 0, equal: 0, uncertain: 0, error: "" })

    title: qsTr("Compare Folders")
    cardWidth: 680
    onScrimClicked: close()

    function refresh() {
        if (recursive && typeof opsCenter !== "undefined" && opsCenter)
            opsCenter.startCompareRecursive(leftPath, rightPath, verifyContent)
        else
            result = windows.compareFolders(leftPath, rightPath)
    }
    Connections {
        target: typeof opsCenter !== "undefined" ? opsCenter : null
        function onCompareChanged() {
            if (dialog.recursive && !opsCenter.comparing && opsCenter.compareResult && opsCenter.compareResult.rows)
                dialog.result = opsCenter.compareResult
        }
    }
    function openFor(leftDir, rightDir) {
        leftPath = leftDir
        rightPath = rightDir
        refresh()
        up = true
        closeButton.forceActiveFocus()
    }
    function close() { up = false }
    Keys.onEscapePressed: dialog.close()

    function statusLabel(status) {
        switch (status) {
        case "left-only": return qsTr("Only left")
        case "right-only": return qsTr("Only right")
        case "changed": return qsTr("Changed")
        case "equal": return qsTr("Equal")
        case "uncertain": return qsTr("Uncertain")
        default: return status
        }
    }
    function statusColor(status) {
        switch (status) {
        case "left-only": return theme.blue
        case "right-only": return theme.cyan
        case "changed": return theme.yellow
        case "equal": return theme.green
        case "uncertain": return theme.secondaryForeground
        default: return theme.foreground
        }
    }

    StashText {
        Layout.fillWidth: true
        size: 12
        color: theme.secondaryForeground
        elide: Text.ElideMiddle
        text: qsTr("Left: %1").arg(dialog.leftPath)
    }
    StashText {
        Layout.fillWidth: true
        size: 12
        color: theme.secondaryForeground
        elide: Text.ElideMiddle
        text: qsTr("Right: %1").arg(dialog.rightPath)
    }
    StashText {
        visible: !!dialog.result.error
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: theme.red
        text: dialog.result.error || ""
    }
    StashText {
        visible: !dialog.result.error
        Layout.fillWidth: true
        size: 12
        color: theme.foreground
        text: qsTr("%1 only left · %2 only right · %3 changed · %4 equal · %5 uncertain")
            .arg(dialog.result.leftOnly || 0)
            .arg(dialog.result.rightOnly || 0)
            .arg(dialog.result.changed || 0)
            .arg(dialog.result.equal || 0)
            .arg(dialog.result.uncertain || 0)
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        StashCheckBox {
            text: qsTr("Recursive subfolders")
            checked: dialog.recursive
            onToggled: { dialog.recursive = checked; if (!checked) dialog.verifyContent = false; dialog.refresh() }
        }
        StashCheckBox {
            text: qsTr("Verify content (SHA-256)")
            enabled: dialog.recursive
            checked: dialog.verifyContent
            onToggled: { dialog.verifyContent = checked; dialog.refresh() }
        }
        PlainButton {
            visible: typeof opsCenter !== "undefined" && !!opsCenter && opsCenter.comparing
            text: qsTr("Cancel Scan")
            onClicked: opsCenter.cancelCompare()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(340, Math.max(120, (dialog.result.rows ? dialog.result.rows.length : 0) * Math.round(32 * theme.textScale) + 8))
        color: Qt.alpha(theme.foreground, 0.03)
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        radius: Math.min(6, theme.radius)
        clip: true

        ListView {
            anchors.fill: parent
            anchors.margins: 4
            model: dialog.result.rows || []
            clip: true
            ScrollBar.vertical: StashScrollBar { }
            delegate: RowLayout {
                required property var modelData
                width: ListView.view.width
                height: Math.round(30 * theme.textScale)
                spacing: 10
                StashText {
                    Layout.preferredWidth: Math.round(92 * theme.textScale)
                    size: 11
                    font.weight: Font.DemiBold
                    color: dialog.statusColor(modelData.status)
                    text: dialog.statusLabel(modelData.status)
                }
                StashText {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    color: theme.foreground
                    text: modelData.name
                }
                StashText {
                    Layout.preferredWidth: Math.round(210 * theme.textScale)
                    size: 11
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    color: theme.secondaryForeground
                    text: modelData.note || ""
                }
            }
        }
        StashText {
            visible: !dialog.result.error && (!dialog.result.rows || dialog.result.rows.length === 0)
            anchors.centerIn: parent
            color: theme.secondaryForeground
            text: qsTr("Both folders are empty")
        }
    }

    actions: [
        PlainButton {
            id: closeButton
            text: qsTr("Close")
            primary: true
            onClicked: dialog.close()
        }
    ]
}
