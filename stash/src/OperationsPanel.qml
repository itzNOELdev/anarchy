import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Format.js" as Format

// Process-wide Operations Center dialog (Phase 13.1–13.3): displays active,
// queued, attention-needed, failed and completed jobs with progress, rate, ETA,
// cancel, clear waiting, reveal destination, copy error details, and dismiss.
StashDialog {
    id: dlg

    property var host: ApplicationWindow.window
    property string notice: ""

    title: qsTr("Operations Center")
    cardWidth: 660
    onScrimClicked: close()

    function openOps() {
        notice = ""
        up = true
        closeBtn.forceActiveFocus()
    }
    function close() {
        up = false
        if (host && host.activePane)
            host.activePane.focusView()
    }
    Keys.onEscapePressed: dlg.close()

    function stateColor(s) {
        if (s === "completed") return theme.green
        if (s === "failed" || s === "partial") return theme.red
        if (s === "attention") return theme.yellow
        if (s === "cancelled") return theme.secondaryForeground
        return theme.accent
    }
    function formatRate(bps) {
        if (!bps || bps <= 0) return ""
        return Format.size(bps) + "/s"
    }
    function formatEta(sec) {
        if (sec === undefined || sec < 0) return ""
        if (sec < 60) return qsTr("%1s left").arg(sec)
        return qsTr("%1m %2s left").arg(Math.floor(sec / 60)).arg(sec % 60)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        StashText {
            Layout.fillWidth: true
            size: 12
            color: theme.secondaryForeground
            text: typeof opsCenter !== "undefined" && opsCenter
                ? qsTr("%1 active · %2 attention · %3 failed").arg(opsCenter.activeCount).arg(opsCenter.attentionCount).arg(opsCenter.failedCount)
                : ""
        }
        PlainButton {
            text: qsTr("Clear Queue")
            enabled: !!dlg.host && !!dlg.host.activePane && dlg.host.activePane.paneFileOps.queued > 0
            onClicked: dlg.host.activePane.paneFileOps.clearQueue()
        }
        PlainButton {
            text: qsTr("Clear Finished")
            onClicked: if (typeof opsCenter !== "undefined" && opsCenter) opsCenter.clearCompleted()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(320 * theme.textScale)
        color: Qt.alpha(theme.foreground, 0.03)
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        radius: Math.min(6, theme.radius)
        clip: true

        ListView {
            id: jobList
            anchors.fill: parent
            anchors.margins: 6
            spacing: 6
            clip: true
            model: typeof opsCenter !== "undefined" && opsCenter ? opsCenter.jobs : []
            ScrollBar.vertical: StashScrollBar { }
            delegate: Rectangle {
                required property var modelData
                width: jobList.width
                implicitHeight: jobCol.implicitHeight + 16
                radius: Math.min(5, theme.radius)
                color: theme.background
                border.width: 1
                border.color: Qt.alpha(dlg.stateColor(modelData.state), 0.35)

                ColumnLayout {
                    id: jobCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 8
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        StashText {
                            size: 11
                            font.weight: Font.DemiBold
                            color: dlg.stateColor(modelData.state)
                            text: String(modelData.state).charAt(0).toUpperCase() + String(modelData.state).slice(1)
                        }
                        StashText {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            color: theme.brightForeground
                            text: modelData.label
                        }
                        PlainButton {
                            visible: modelData.state === "running" && !!dlg.host && !!dlg.host.activePane && dlg.host.activePane.paneFileOps.busy.length > 0
                            text: dlg.host && dlg.host.activePane && dlg.host.activePane.paneFileOps.paused ? qsTr("Resume") : qsTr("Pause")
                            onClicked: dlg.host.activePane.paneFileOps.togglePause()
                        }
                        PlainButton {
                            visible: modelData.state === "running" && !!dlg.host && !!dlg.host.activePane && dlg.host.activePane.paneFileOps.busy.length > 0
                            text: qsTr("Cancel")
                            onClicked: dlg.host.activePane.paneFileOps.cancel()
                        }
                        PlainButton {
                            visible: !!modelData.destination && modelData.destination.startsWith("/")
                            text: qsTr("Reveal")
                            onClicked: {
                                if (dlg.host && dlg.host.activePane)
                                    dlg.host.activePane.paneBackend.navigate(modelData.destination)
                                dlg.close()
                            }
                        }
                        PlainButton {
                            visible: modelData.state === "failed" || modelData.state === "partial"
                            text: qsTr("Retry")
                            onClicked: {
                                if (opsCenter.retryJob(modelData.id))
                                    dlg.notice = qsTr("Re-queued job. Review destination and conflicts before re-running.")
                            }
                        }
                        PlainButton {
                            visible: !!modelData.error
                            text: qsTr("Copy Error")
                            onClicked: {
                                if (dlg.host && dlg.host.activePane)
                                    dlg.host.activePane.paneFileOps.yank([opsCenter.errorDetails(modelData.id)])
                                dlg.notice = qsTr("Copied error details.")
                            }
                        }
                        IconButton {
                            glyph: "close"
                            glyphSize: 12
                            implicitWidth: 24; implicitHeight: 24
                            text: qsTr("Dismiss")
                            onClicked: opsCenter.dismissJob(modelData.id)
                        }
                    }
                    StashText {
                        visible: !!modelData.destination
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        size: 11
                        color: theme.secondaryForeground
                        text: modelData.destination
                    }
                    ProgressBar {
                        visible: modelData.state === "running" || modelData.state === "preparing"
                        Layout.fillWidth: true
                        indeterminate: modelData.progress < 0
                        value: modelData.progress >= 0 ? modelData.progress : 0
                    }
                    StashText {
                        visible: text.length > 0
                        Layout.fillWidth: true
                        size: 11
                        color: modelData.error ? theme.red : theme.secondaryForeground
                        elide: Text.ElideRight
                        text: {
                            if (modelData.error) return modelData.error
                            const parts = []
                            if (modelData.total > 0) parts.push(modelData.done + " / " + modelData.total)
                            if (modelData.bytes > 0) parts.push(Format.size(modelData.bytes))
                            const r = dlg.formatRate(modelData.rateBps)
                            if (r) parts.push(r)
                            const eta = dlg.formatEta(modelData.etaSeconds)
                            if (eta) parts.push(eta)
                            return parts.join(" · ")
                        }
                    }
                }
            }
        }
        StashText {
            visible: jobList.count === 0
            anchors.centerIn: parent
            color: theme.secondaryForeground
            text: qsTr("No file operations in this session.")
        }
    }

    // Queued transfers with reorder and dequeue controls (Phase 13.3).
    ColumnLayout {
        visible: !!dlg.host && !!dlg.host.activePane && dlg.host.activePane.paneFileOps.queued > 0
        Layout.fillWidth: true
        spacing: 4
        StashText { size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Waiting Queue") }
        Repeater {
            model: dlg.host && dlg.host.activePane ? dlg.host.activePane.paneFileOps.queue : []
            RowLayout {
                id: qRow
                required property string modelData
                required property int index
                Layout.fillWidth: true
                spacing: 4
                StashText { Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.foreground; text: qRow.modelData }
                IconButton {
                    glyph: "back"; rotation: 90; glyphSize: 11; implicitWidth: 22; implicitHeight: 22
                    enabled: qRow.index > 0
                    text: qsTr("Move up")
                    onClicked: {
                        if (!dlg.host.activePane.paneFileOps.moveQueued(qRow.index, -1))
                            dlg.notice = qsTr("Can't reorder past a queued transfer sharing the same path.")
                    }
                }
                IconButton {
                    glyph: "forward"; rotation: 90; glyphSize: 11; implicitWidth: 22; implicitHeight: 22
                    enabled: qRow.index < dlg.host.activePane.paneFileOps.queued - 1
                    text: qsTr("Move down")
                    onClicked: {
                        if (!dlg.host.activePane.paneFileOps.moveQueued(qRow.index, 1))
                            dlg.notice = qsTr("Can't reorder past a queued transfer sharing the same path.")
                    }
                }
                IconButton {
                    glyph: "close"; glyphSize: 11; implicitWidth: 22; implicitHeight: 22
                    text: qsTr("Remove from queue")
                    onClicked: dlg.host.activePane.paneFileOps.dequeue(qRow.index)
                }
            }
        }
    }

    StashText {
        visible: dlg.notice.length > 0
        Layout.fillWidth: true
        size: 12
        color: theme.accent
        text: dlg.notice
    }

    actions: [
        PlainButton { id: closeBtn; text: qsTr("Close"); primary: true; onClicked: dlg.close() }
    ]
}
