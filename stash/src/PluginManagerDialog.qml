import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs

// Plugin Manager & Integration Roadmap (Phase 16.1-16.5).
// Distinguishes unrestricted local scripts from sandboxing, requires explicit
// approval for newly installed local plugins, stages updates atomically so a
// failed update keeps the prior working version, and surfaces redacted errors.
StashDialog {
    id: dlg
    objectName: "pluginManagerDialog"

    property int tab: 0 // 0=Installed, 1=Provider Roadmap
    property string configPluginId: ""
    property string notice: ""
    property string errorText: ""

    title: qsTr("Plugins & Integrations")
    cardWidth: 700
    onScrimClicked: close()

    function openDialog() {
        tab = 0
        configPluginId = ""
        notice = ""
        errorText = ""
        up = true
        closeBtn.forceActiveFocus()
    }
    function close() { up = false }

    Keys.onEscapePressed: dlg.close()

    FolderDialog {
        id: installPicker
        title: qsTr("Install Local Plugin Folder")
        onAccepted: {
            const path = decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, ""))
            const res = plugins.installLocalPlugin(path)
            if (res.ok) {
                dlg.errorText = ""
                dlg.notice = res.needsApproval
                    ? qsTr("Installed '%1'. Review access below and click Approve & Enable to activate.").arg(res.id)
                    : qsTr("Updated '%1' successfully.").arg(res.id)
            } else {
                dlg.notice = ""
                dlg.errorText = res.error || qsTr("Could not install plugin.")
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        PlainButton { text: qsTr("Installed Plugins"); primary: dlg.tab === 0; onClicked: dlg.tab = 0 }
        PlainButton { text: qsTr("Integration Roadmap"); primary: dlg.tab === 1; onClicked: dlg.tab = 1 }
        Item { Layout.fillWidth: true }
        PlainButton { text: qsTr("Install Local…"); onClicked: installPicker.open() }
        PlainButton { text: qsTr("Refresh"); onClicked: plugins.refresh() }
    }

    StashText {
        Layout.fillWidth: true; size: 11; wrapMode: Text.Wrap; color: theme.secondaryForeground
        text: qsTr("Trust notice: manifest declarations are informational only. Local Stash plugins run as unrestricted user-session scripts; review them before enabling.")
    }

    // --- Installed plugins tab ---
    Flickable {
        visible: dlg.tab === 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(380, Math.max(160, installedCol.implicitHeight + 8))
        contentHeight: installedCol.implicitHeight
        clip: true
        ColumnLayout {
            id: installedCol
            width: parent.width
            spacing: 8
            Repeater {
                model: typeof plugins !== "undefined" && plugins ? plugins.catalog : []
                Rectangle {
                    id: pCard
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: pInner.implicitHeight + 14
                    color: Qt.alpha(theme.lighterBackground, 0.7)
                    border.width: 1
                    border.color: pCard.modelData.lastError ? theme.red : (!pCard.modelData.approved ? theme.yellow : Qt.alpha(theme.foreground, 0.16))
                    radius: Math.min(theme.radius, 8)
                    ColumnLayout {
                        id: pInner
                        anchors.fill: parent
                        anchors.margins: 7
                        spacing: 4
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            StashText {
                                size: 13; font.weight: Font.DemiBold; color: theme.brightForeground
                                text: pCard.modelData.id + "  v" + pCard.modelData.version
                            }
                            StashText {
                                size: 11; color: theme.secondaryForeground
                                text: pCard.modelData.origin + " · " + pCard.modelData.sandbox
                            }
                            Item { Layout.fillWidth: true }
                            StashText {
                                size: 11
                                color: !pCard.modelData.approved ? theme.yellow : (pCard.modelData.active ? theme.green : theme.secondaryForeground)
                                text: !pCard.modelData.approved ? qsTr("Pending approval") : (pCard.modelData.enabled ? qsTr("Enabled") : qsTr("Disabled"))
                            }
                        }
                        StashText {
                            visible: (pCard.modelData.description || "").length > 0
                            Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.foreground
                            text: pCard.modelData.description || ""
                        }
                        StashText {
                            Layout.fillWidth: true; size: 11; color: theme.secondaryForeground
                            text: qsTr("Capabilities: %1").arg((pCard.modelData.capabilities || []).join(", ") || qsTr("none"))
                                + ((pCard.modelData.permissions || []).length > 0
                                    ? (" · " + qsTr("Requests: %1").arg(pCard.modelData.permissions.join(", "))) : "")
                        }
                        StashText {
                            visible: (pCard.modelData.missingRequirements || []).length > 0
                            Layout.fillWidth: true; size: 11; color: theme.yellow
                            text: qsTr("Missing requirements: %1").arg((pCard.modelData.missingRequirements || []).join(", "))
                        }
                        StashText {
                            visible: (pCard.modelData.lastError || "").length > 0
                            Layout.fillWidth: true; size: 11; wrapMode: Text.Wrap; color: theme.red
                            text: qsTr("Last error (%1): %2").arg(pCard.modelData.failureCount || 0).arg(pCard.modelData.lastError || "")
                        }
                        RowLayout {
                            spacing: 6
                            PlainButton {
                                visible: !pCard.modelData.approved
                                text: qsTr("Approve & Enable")
                                onClicked: plugins.setPluginApproved(pCard.modelData.id, true)
                            }
                            PlainButton {
                                visible: !!pCard.modelData.approved
                                text: pCard.modelData.enabled ? qsTr("Disable") : qsTr("Enable")
                                onClicked: plugins.setPluginEnabled(pCard.modelData.id, !pCard.modelData.enabled)
                            }
                            PlainButton {
                                visible: !!pCard.modelData.active && (pCard.modelData.lastError || "").length > 0
                                text: qsTr("Retry")
                                onClicked: plugins.retryPlugin(pCard.modelData.id)
                            }
                            PlainButton {
                                text: qsTr("Config")
                                onClicked: {
                                    dlg.configPluginId = pCard.modelData.id
                                    cfgEdit.text = plugins.readPluginConfig(pCard.modelData.id)
                                }
                            }
                            PlainButton {
                                visible: !pCard.modelData.bundled
                                text: qsTr("Remove")
                                destructive: true
                                onClicked: {
                                    const res = plugins.removePlugin(pCard.modelData.id)
                                    if (!res.ok) dlg.errorText = res.error || qsTr("Could not remove plugin.")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Inline per-plugin JSON config editor (Phase 16.2).
    ColumnLayout {
        visible: dlg.tab === 0 && dlg.configPluginId.length > 0
        Layout.fillWidth: true
        spacing: 4
        StashText { size: 11; font.weight: Font.DemiBold; color: theme.secondaryForeground; text: qsTr("Config: %1.json").arg(dlg.configPluginId) }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 90
            color: Qt.alpha(theme.background, 0.7)
            border.width: 1
            border.color: Qt.alpha(theme.foreground, 0.16)
            radius: Math.min(theme.radius, 6)
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentHeight: cfgEdit.implicitHeight
                clip: true
                TextEdit {
                    id: cfgEdit
                    width: parent.width
                    font.family: theme.fontFamily
                    color: theme.foreground
                    wrapMode: TextEdit.WrapAnywhere
                }
            }
        }
        RowLayout {
            spacing: 6
            PlainButton {
                text: qsTr("Save Config")
                primary: true
                onClicked: {
                    const res = plugins.writePluginConfig(dlg.configPluginId, cfgEdit.text)
                    if (res.ok) { dlg.errorText = ""; dlg.notice = qsTr("Saved config for '%1'.").arg(dlg.configPluginId); dlg.configPluginId = "" }
                    else { dlg.notice = ""; dlg.errorText = res.error || qsTr("Invalid config JSON.") }
                }
            }
            PlainButton { text: qsTr("Cancel"); onClicked: dlg.configPluginId = "" }
        }
    }

    // --- External Provider Roadmap tab (16.5) ---
    Flickable {
        visible: dlg.tab === 1
        Layout.fillWidth: true
        Layout.preferredHeight: 300
        contentHeight: roadCol.implicitHeight
        clip: true
        ColumnLayout {
            id: roadCol
            width: parent.width
            spacing: 8
            Repeater {
                model: typeof plugins !== "undefined" && plugins ? plugins.externalRoadmap : []
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: rInner.implicitHeight + 12
                    color: Qt.alpha(theme.lighterBackground, 0.55)
                    border.width: 1
                    border.color: Qt.alpha(theme.foreground, 0.14)
                    radius: Math.min(theme.radius, 6)
                    ColumnLayout {
                        id: rInner
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 2
                        StashText { size: 12; font.weight: Font.DemiBold; color: theme.brightForeground; text: modelData.name }
                        StashText { Layout.fillWidth: true; size: 11; wrapMode: Text.Wrap; color: theme.foreground; text: modelData.scope }
                        StashText {
                            Layout.fillWidth: true; size: 11; wrapMode: Text.Wrap; color: theme.secondaryForeground
                            text: qsTr("Install: %1 · Auth: %2 · Offline: %3").arg(modelData.install, modelData.auth, modelData.offline)
                        }
                    }
                }
            }
        }
    }

    StashText { visible: dlg.notice.length > 0; Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.green; text: dlg.notice }
    StashText { visible: dlg.errorText.length > 0; Layout.fillWidth: true; size: 12; wrapMode: Text.Wrap; color: theme.red; text: dlg.errorText }

    actions: [
        PlainButton { id: closeBtn; text: qsTr("Close"); onClicked: dlg.close() }
    ]
}
