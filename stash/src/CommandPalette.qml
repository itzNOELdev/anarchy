import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Stash 1.0

// Command Palette (Ctrl+Shift+P, Phase 9.3). Ranks exact/prefix matches above
// word-boundary and fuzzy matches, displays shortcut keycaps, scope and
// disabled reasons, invokes actions once through the shared ActionRegistry,
// and never executes the query as a shell command.
StashDialog {
    id: palette

    property var host: ApplicationWindow.window
    property var results: []
    property int currentIndex: 0
    property var restoreFocusItem: null

    title: qsTr("Command Palette")
    cardWidth: 560
    onScrimClicked: dismiss()

    function openPalette() {
        restoreFocusItem = host ? host.activeFocusItem : null
        queryField.text = ""
        refresh()
        up = true
        queryField.forceActiveFocus()
        Qt.callLater(() => { if (palette.up) queryField.forceActiveFocus() })
    }

    function stepSelection(delta) {
        const count = palette.results.length
        if (count === 0)
            return
        if (palette.currentIndex < 0)
            palette.currentIndex = delta > 0 ? 0 : count - 1
        else
            palette.currentIndex = (palette.currentIndex + delta + count) % count
        resultList.positionViewAtIndex(palette.currentIndex, ListView.Contain)
    }

    function dismiss() {
        up = false
        if (restoreFocusItem && restoreFocusItem.forceActiveFocus)
            restoreFocusItem.forceActiveFocus()
        else if (host && host.activePane)
            host.activePane.focusView()
    }

    function refresh() {
        if (typeof actionRegistry === "undefined" || !actionRegistry || !host) {
            results = []
            return
        }
        const ctx = host.actionContext ? host.actionContext() : {}
        results = actionRegistry.search(queryField.text, ctx)
        currentIndex = results.length > 0 ? 0 : -1
    }

    function invokeSelected() {
        if (currentIndex < 0 || currentIndex >= results.length)
            return
        const item = results[currentIndex]
        if (!item || !item.enabled)
            return
        dismiss()
        if (host && host.executeAction)
            host.executeAction(item.id)
    }

    Keys.onEscapePressed: palette.dismiss()
    Keys.onUpPressed: (event) => { palette.stepSelection(-1); event.accepted = true }
    Keys.onDownPressed: (event) => { palette.stepSelection(1); event.accepted = true }
    Keys.onReturnPressed: (event) => { palette.invokeSelected(); event.accepted = true }
    Keys.onEnterPressed: (event) => { palette.invokeSelected(); event.accepted = true }

    PlainField {
        id: queryField
        objectName: "paletteQueryField"
        Layout.fillWidth: true
        placeholderText: qsTr("Type a command…")
        onTextEdited: palette.refresh()
        onAccepted: palette.invokeSelected()
        Keys.onUpPressed: (event) => { palette.stepSelection(-1); event.accepted = true }
        Keys.onDownPressed: (event) => { palette.stepSelection(1); event.accepted = true }
        Keys.onEscapePressed: palette.dismiss()
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(Math.round(340 * theme.textScale),
                                         Math.max(Math.round(80 * theme.textScale),
                                                  palette.results.length * Math.round(44 * theme.textScale) + 8))
        color: Qt.alpha(theme.foreground, 0.03)
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        radius: Math.min(6, theme.radius)
        clip: true

        ListView {
            id: resultList
            objectName: "paletteResultList"
            anchors.fill: parent
            anchors.margins: 4
            model: palette.results
            currentIndex: palette.currentIndex
            keyNavigationEnabled: false
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StashScrollBar { }
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: resultList.width
                height: Math.round(42 * theme.textScale)
                radius: Math.min(4, theme.radius)
                border.width: palette.currentIndex === index ? 1 : 0
                border.color: Qt.alpha(theme.accent, 0.45)
                color: palette.currentIndex === index ? Qt.alpha(theme.accent, 0.18)
                     : rowHover.hovered && InputMode.pointer ? Qt.alpha(theme.foreground, 0.08)
                     : "transparent"
                opacity: modelData.enabled ? 1 : 0.6

                HoverHandler { id: rowHover; cursorShape: modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                TapHandler {
                    onTapped: {
                        palette.currentIndex = row.index
                        if (row.modelData.enabled)
                            palette.invokeSelected()
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10

                    Glyph {
                        name: row.modelData.icon || "forward"
                        size: 15
                        color: row.modelData.enabled ? theme.accent : theme.secondaryForeground
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        StashText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: row.modelData.enabled ? theme.brightForeground : theme.secondaryForeground
                            text: row.modelData.name
                            horizontalAlignment: Text.AlignLeft
                        }
                        StashText {
                            Layout.fillWidth: true
                            size: 11
                            elide: Text.ElideRight
                            color: row.modelData.enabled ? theme.secondaryForeground : theme.red
                            horizontalAlignment: Text.AlignLeft
                            text: row.modelData.enabled
                                ? (row.modelData.category + " · " + row.modelData.scope)
                                : row.modelData.disabledReason
                        }
                    }
                    Rectangle {
                        visible: !!row.modelData.primaryShortcut
                        implicitWidth: keyText.implicitWidth + 12
                        implicitHeight: Math.round(22 * theme.textScale)
                        radius: Math.min(4, theme.radius)
                        color: Qt.alpha(theme.foreground, 0.06)
                        border.width: 1
                        border.color: Qt.alpha(theme.foreground, 0.16)
                        StashText {
                            id: keyText
                            anchors.centerIn: parent
                            size: 11
                            color: theme.accent
                            text: row.modelData.primaryShortcut || ""
                        }
                    }
                }
            }
        }

        StashText {
            visible: palette.results.length === 0
            anchors.centerIn: parent
            color: theme.secondaryForeground
            text: qsTr("No matching commands")
        }
    }
}
