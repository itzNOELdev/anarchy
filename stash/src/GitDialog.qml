import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// Read-only Git inspector and diff preview (Phase 15.1-15.2).
// Never runs automatic fetch, checkout, submodule init, hooks or external diff.
StashDialog {
    id: dlg
    objectName: "gitDialog"

    property string folderPath: ""
    property string targetPath: ""

    title: qsTr("Git Status & Diff")
    cardWidth: 680
    onScrimClicked: close()

    function openFor(folder, filePath) {
        folderPath = folder || ""
        targetPath = filePath || ""
        if (typeof gitProvider !== "undefined" && gitProvider) {
            if (gitProvider.enabled) {
                gitProvider.refreshNow(folderPath)
                gitProvider.loadDiff(targetPath)
            }
        }
        up = true
        closeBtn.forceActiveFocus()
    }
    function close() { up = false }

    Keys.onEscapePressed: dlg.close()

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        StashCheckBox {
            text: qsTr("Enable Git indicators while browsing")
            checked: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.enabled
            onToggled: {
                if (typeof gitProvider !== "undefined" && gitProvider) {
                    gitProvider.enabled = checked
                    if (checked) {
                        gitProvider.refreshNow(dlg.folderPath)
                        gitProvider.loadDiff(dlg.targetPath)
                    }
                }
            }
        }
        Item { Layout.fillWidth: true }
        PlainButton {
            visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.available && !gitProvider.currentRepoRoot
            text: qsTr("Initialize Repository")
            onClicked: gitProvider.initRepo(dlg.folderPath)
        }
    }

    StashText {
        visible: typeof gitProvider !== "undefined" && !!gitProvider && !gitProvider.available
        Layout.fillWidth: true; size: 12; color: theme.yellow
        text: qsTr("Git is not installed on this system.")
    }

    RowLayout {
        visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.currentRepoRoot.length > 0
        Layout.fillWidth: true
        spacing: 8
        StashText {
            Layout.fillWidth: true; size: 12; elide: Text.ElideMiddle; color: theme.brightForeground
            text: qsTr("Repo: %1 · Branch: %2").arg(gitProvider.currentRepoRoot).arg(gitProvider.currentBranch || qsTr("unknown"))
                + (gitProvider.currentWorktree ? qsTr(" [worktree]") : "")
                + (gitProvider.currentDetached ? qsTr(" [detached]") : "")
                + (gitProvider.currentUnborn ? qsTr(" [unborn]") : "")
        }
        PlainButton {
            visible: dlg.targetPath.length > 0
            text: qsTr("Copy Rel Path")
            onClicked: {
                const rel = gitProvider.repoRelativePath(dlg.targetPath)
                if (rel) fileOps.yank([rel])
            }
        }
        PlainButton {
            visible: dlg.targetPath.length > 0
            text: qsTr("Open in Editor")
            onClicked: gitProvider.openInEditor(dlg.targetPath)
        }
        PlainButton {
            visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.currentRemoteUrl.length > 0
            text: qsTr("Open Remote")
            onClicked: gitProvider.openRemoteUrl()
        }
    }

    Rectangle {
        visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.currentRepoRoot.length > 0
        Layout.fillWidth: true
        Layout.preferredHeight: 300
        color: Qt.alpha(theme.background, 0.7)
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.16)
        radius: Math.min(theme.radius, 6)
        clip: true
        Flickable {
            anchors.fill: parent
            anchors.margins: 8
            contentWidth: Math.max(width, diffLabel.implicitWidth)
            contentHeight: diffLabel.implicitHeight
            clip: true
            StashText {
                id: diffLabel
                font.family: theme.fontFamily
                size: 11
                color: theme.foreground
                text: (typeof gitProvider !== "undefined" && gitProvider ? gitProvider.diffText : "")
                      + (typeof gitProvider !== "undefined" && gitProvider && gitProvider.diffTruncated
                          ? qsTr("\n\n[Diff truncated at 256 KiB]") : "")
            }
        }
    }

    StashText {
        visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.lastError.length > 0
        Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.red; text: gitProvider.lastError
    }

    actions: [
        PlainButton {
            visible: typeof gitProvider !== "undefined" && !!gitProvider && gitProvider.enabled && gitProvider.currentRepoRoot.length > 0
            text: qsTr("Refresh")
            onClicked: {
                gitProvider.refreshNow(dlg.folderPath)
                gitProvider.loadDiff(dlg.targetPath)
            }
        },
        PlainButton { id: closeBtn; text: qsTr("Close"); onClicked: dlg.close() }
    ]
}
