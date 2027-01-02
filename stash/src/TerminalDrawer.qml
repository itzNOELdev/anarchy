import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// Separately enabled PTY-backed terminal drawer bound to stable tab pageId
// (Phase 15.3-15.4). Uses libvterm VT100/xterm cell-grid emulation when built
// with libvterm-devel (real interactive keys, colors, cursor & alt-screen TUIs).
// Dragging paths inserts POSIX single-quoted text without executing it; hiding
// never terminates running processes.
Rectangle {
    id: drawer
    objectName: "terminalDrawer"

    property var host: null
    readonly property bool vtermMode: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.usingVterm
    readonly property bool shown: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.enabled && terminalSession.open
    readonly property int targetHeight: Math.round(250 * theme.textScale)
    readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
        ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
    property real reveal: shown ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: drawer.animDuration; easing.type: Easing.OutCubic } }
    visible: shown || reveal > 0.01
    enabled: shown
    clip: true
    onShownChanged: {
        if (shown) {
            Qt.callLater(() => {
                if (drawer.vtermMode)
                    gridFocus.forceActiveFocus()
                else
                    cmdField.forceActiveFocus()
            })
        }
    }
    height: Math.round(targetHeight * reveal)
    color: theme.background
    border.width: 1
    border.color: Qt.alpha(theme.foreground, 0.16)

    property bool confirmStop: false
    property var cmdHistory: []
    property int historyPos: -1

    function updateTermSize() {
        if (!vtermMode || !shown || gridFocus.width <= 0 || gridFocus.height <= 0)
            return
        const charW = Math.max(6, Math.round(7.2 * theme.textScale))
        const lineH = Math.max(12, Math.round(15 * theme.textScale))
        const cols = Math.max(40, Math.floor((gridFocus.width - 14) / charW))
        const rows = Math.max(5, Math.floor((gridFocus.height - 14) / lineH))
        terminalSession.resizeTerminal(rows, cols)
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: drawer.targetHeight
        anchors.margins: 8
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StashText {
                size: 12; font.weight: Font.DemiBold; color: theme.brightForeground
                text: (drawer.vtermMode ? qsTr("Terminal (VT)") : qsTr("Terminal"))
                    + (typeof terminalSession !== "undefined" && terminalSession && terminalSession.foregroundBusy ? qsTr(" · Running") : "")
            }
            StashCheckBox {
                text: qsTr("Follow Folder")
                checked: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.followFolder
                onToggled: terminalSession.followFolder = checked
            }
            StashCheckBox {
                text: qsTr("Sync From Shell")
                checked: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.syncFromShell
                onToggled: terminalSession.syncFromShell = checked
            }
            Item { Layout.fillWidth: true }
            PlainButton {
                text: qsTr("External Terminal")
                onClicked: {
                    if (drawer.host && drawer.host.activePane)
                        drawer.host.activePane.paneFileOps.openTerminal(drawer.host.activePane.paneBackend.path)
                }
            }
            PlainButton {
                text: qsTr("Ctrl+C")
                enabled: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.sessionRunning
                onClicked: terminalSession.sendInterrupt()
            }
            PlainButton {
                text: qsTr("End Session")
                enabled: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.sessionRunning
                onClicked: {
                    if (terminalSession.foregroundBusy)
                        drawer.confirmStop = true
                    else
                        terminalSession.stopForPage(terminalSession.activePageId)
                }
            }
            PlainButton {
                text: qsTr("Hide")
                onClicked: terminalSession.open = false
            }
        }

        RowLayout {
            visible: drawer.confirmStop
            Layout.fillWidth: true
            spacing: 8
            StashText { Layout.fillWidth: true; size: 12; color: theme.yellow; text: qsTr("A command is running in this terminal. Stop the session anyway?") }
            PlainButton {
                text: qsTr("Stop Session")
                destructive: true
                onClicked: {
                    drawer.confirmStop = false
                    terminalSession.stopForPage(terminalSession.activePageId)
                }
            }
            PlainButton { text: qsTr("Keep Running"); onClicked: drawer.confirmStop = false }
        }

        Rectangle {
            id: gridFocus
            Layout.fillWidth: true
            Layout.fillHeight: true
            focus: drawer.vtermMode
            activeFocusOnTab: drawer.vtermMode
            color: Qt.alpha(theme.lighterBackground, 0.55)
            border.width: 1
            border.color: termDrop.containsDrag || (drawer.vtermMode && gridFocus.activeFocus)
                          ? theme.accent : Qt.alpha(theme.foreground, 0.16)
            radius: Math.min(theme.radius, 4)
            clip: true

            onWidthChanged: drawer.updateTermSize()
            onHeightChanged: drawer.updateTermSize()

            Keys.onPressed: (event) => {
                if (!drawer.vtermMode || typeof terminalSession === "undefined" || !terminalSession)
                    return
                if (!terminalSession.sessionRunning && drawer.host && drawer.host.activePane)
                    terminalSession.startForPage(terminalSession.activePageId, drawer.host.activePane.paneBackend.path)
                terminalSession.sendKey(event.key, event.modifiers, event.text)
                event.accepted = true
            }

            TapHandler {
                onTapped: {
                    if (drawer.vtermMode)
                        gridFocus.forceActiveFocus()
                }
            }

            Flickable {
                id: termFlick
                anchors.fill: parent
                anchors.margins: 6
                contentWidth: termOut.implicitWidth
                contentHeight: termOut.implicitHeight
                clip: true
                onContentHeightChanged: {
                    if (!drawer.vtermMode && contentHeight > height)
                        contentY = contentHeight - height
                }
                StashText {
                    id: termOut
                    width: drawer.vtermMode ? Math.max(termFlick.width, implicitWidth) : termFlick.width
                    font.family: theme.fontFamily
                    size: 11
                    wrapMode: drawer.vtermMode ? Text.NoWrap : Text.WrapAnywhere
                    textFormat: Text.RichText
                    color: theme.foreground
                    text: typeof terminalSession !== "undefined" && terminalSession ? terminalSession.outputHtml : ""
                }
            }

            DropArea {
                id: termDrop
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: (drop) => {
                    if (drop.hasUrls && typeof terminalSession !== "undefined" && terminalSession) {
                        const paths = []
                        for (let i = 0; i < drop.urls.length; ++i) {
                            const s = drop.urls[i].toString()
                            if (s.startsWith("file://"))
                                paths.push(decodeURIComponent(s.slice(7)))
                        }
                        if (paths.length > 0) {
                            terminalSession.insertQuotedPaths(paths)
                            drop.accept(Qt.CopyAction)
                        }
                    }
                }
            }
        }

        // Fallback line-input row used only when built without libvterm.
        RowLayout {
            visible: !drawer.vtermMode
            Layout.fillWidth: true
            spacing: 6
            PlainField {
                id: cmdField
                Layout.fillWidth: true
                font.family: theme.fontFamily
                placeholderText: qsTr("Type command and press Enter (or drag files above to insert quoted paths)…")
                onAccepted: {
                    if (typeof terminalSession !== "undefined" && terminalSession) {
                        if (!terminalSession.sessionRunning && drawer.host && drawer.host.activePane)
                            terminalSession.startForPage(terminalSession.activePageId, drawer.host.activePane.paneBackend.path)
                        if (text.length > 0) {
                            const next = drawer.cmdHistory.slice()
                            next.push(text)
                            drawer.cmdHistory = next.slice(-50)
                            drawer.historyPos = -1
                        }
                        terminalSession.sendLine(text)
                        text = ""
                    }
                }
            }
            PlainButton { text: qsTr("Send"); onClicked: cmdField.accepted() }
        }
    }
}
