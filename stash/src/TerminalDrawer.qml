import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// Separately enabled PTY-backed terminal drawer bound to stable tab pageId
// (Phase 15.3-15.4). Dragging paths inserts POSIX single-quoted text without
// executing it; hiding never terminates running processes.
Rectangle {
    id: drawer
    objectName: "terminalDrawer"

    property var host: null
    readonly property bool shown: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.enabled && terminalSession.open
    visible: shown
    onShownChanged: if (shown) Qt.callLater(() => cmdField.forceActiveFocus())
    height: shown ? Math.round(220 * theme.textScale) : 0
    color: theme.background
    border.width: 1
    border.color: Qt.alpha(theme.foreground, 0.16)

    property bool confirmStop: false
    property var cmdHistory: []
    property int historyPos: -1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            StashText {
                size: 12; font.weight: Font.DemiBold; color: theme.brightForeground
                text: qsTr("Terminal")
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
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Qt.alpha(theme.lighterBackground, 0.6)
            border.width: 1
            border.color: termDrop.containsDrag ? theme.accent : Qt.alpha(theme.foreground, 0.16)
            radius: Math.min(theme.radius, 4)
            clip: true

            Flickable {
                id: termFlick
                anchors.fill: parent
                anchors.margins: 6
                contentWidth: width
                contentHeight: termOut.implicitHeight
                clip: true
                onContentHeightChanged: {
                    if (contentHeight > height)
                        contentY = contentHeight - height
                }
                StashText {
                    id: termOut
                    width: termFlick.width
                    font.family: theme.fontFamily
                    size: 11
                    wrapMode: Text.WrapAnywhere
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

        RowLayout {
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
                Keys.onUpPressed: {
                    if (drawer.cmdHistory.length === 0) return
                    if (drawer.historyPos < 0) drawer.historyPos = drawer.cmdHistory.length - 1
                    else if (drawer.historyPos > 0) drawer.historyPos -= 1
                    text = drawer.cmdHistory[drawer.historyPos]
                }
                Keys.onDownPressed: {
                    if (drawer.historyPos < 0) return
                    drawer.historyPos += 1
                    if (drawer.historyPos >= drawer.cmdHistory.length) { drawer.historyPos = -1; text = "" }
                    else text = drawer.cmdHistory[drawer.historyPos]
                }
            }
            PlainButton {
                text: qsTr("Tab")
                enabled: typeof terminalSession !== "undefined" && !!terminalSession && terminalSession.sessionRunning
                onClicked: terminalSession.sendInput(cmdField.text + "\t")
            }
            PlainButton {
                text: qsTr("Send")
                onClicked: cmdField.accepted()
            }
        }
    }
}
