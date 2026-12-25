import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Coding agent subscriptions (Claude, Codex, Grok, Gemini) and the shared
// AGENTS.md instructions.
SettingsPage {
    id: page
    configFiles: ["agents"]
    pane: "agents"
    title: qsTr("Agents")
    tagline: page.activeSummary
    glyph: "\u{F06A9}"
    description: qsTr("Manage your coding agents' subscriptions and the instructions they share.")
    lists: ["agentAccounts", "agentInfo"]
    pollMs: 15000

    readonly property var providers: backend.lists.agentAccounts || []
    readonly property var info: backend.lists.agentInfo || ({})
    readonly property bool working: ["agent.accountUse", "agent.accountThreshold", "agent.accountRename",
                                     "agent.instructionsLink"]
                                    .some(a => backend.busy.indexOf(a) >= 0)
    readonly property string activeSummary: {
        const signed = providers.filter(p => (p.accounts || []).some(a => a.signedIn)).map(p => p.name)
        return signed.length > 0 ? signed.join(", ") : ""
    }

    function usageText(account) {
        const parts = []
        if (account.plan) parts.push(account.plan)
        if (account.email) parts.push(account.email)
        const limits = account.limits || []
        if (limits.length > 0) {
            const top = limits.reduce((best, l) => (l.percent || 0) > (best.percent || 0) ? l : best, limits[0])
            const pct = Math.round((top.percent || 0) * 100)
            parts.push(qsTr("%1: %2%").arg(top.title || top.label || qsTr("Usage")).arg(pct.toLocaleString(Qt.locale(), 'f', 0)))
        }
        return parts.join(" · ")
    }

    // ---- Coding Agent Subscriptions -----------------------------------------
    Repeater {
        model: page.providers
        delegate: SettingsGroup {
            id: provGroup
            required property var modelData
            readonly property var accounts: modelData.accounts || []
            Layout.fillWidth: true
            title: modelData.name || modelData.provider
            footer: qsTr("Anarchy notifies you when an account nears its limit so you can switch cleanly.")

            Repeater {
                model: provGroup.accounts
                delegate: SettingRow {
                    id: accRow
                    required property var modelData
                    readonly property bool isActive: modelData.active === true
                    readonly property bool signedIn: modelData.signedIn === true
                    label: modelData.label || modelData.id
                    sublabel: signedIn ? (page.usageText(modelData) || qsTr("Signed in")) : qsTr("Not signed in")
                    glyph: isActive && signedIn ? "\u{F012C}" : "\u{F0004}"
                    tint: isActive && signedIn ? ui.accent : ui.fg
                    selected: isActive && signedIn
                    DenButton {
                        visible: !accRow.isActive && accRow.signedIn
                        text: qsTr("Use")
                        enabled: !page.working
                        onClicked: backend.act("agent.accountUse", [provGroup.modelData.provider, accRow.modelData.id], ["agentAccounts"])
                    }
                    DenButton {
                        visible: accRow.signedIn
                        glyph: "\u{F03EB}"
                        bordered: false
                        tooltip: qsTr("Rename")
                        enabled: !page.working
                        onClicked: {
                            renameDialog.provider = provGroup.modelData.provider
                            renameDialog.accountId = accRow.modelData.id
                            renameDialog.currentLabel = accRow.modelData.label || accRow.modelData.id
                            renameDialog.open()
                        }
                    }
                    DenButton {
                        visible: accRow.signedIn && !accRow.modelData.primary
                        glyph: "\u{F0A7A}"
                        bordered: false
                        tooltip: qsTr("Remove")
                        onClicked: backend.act("agent.accountRemove", [provGroup.modelData.provider, accRow.modelData.id], ["agentAccounts"])
                    }
                }
            }

            SettingRow {
                label: qsTr("Switch alert threshold")
                sublabel: qsTr("Offer to switch accounts when usage reaches this level")
                ChoiceBox {
                    maxWidth: ui.s(140)
                    readonly property var levels: [70, 75, 80, 85, 90, 95, 100]
                    model: levels.map(n => ({ value: n, text: qsTr("%1%").arg(n.toLocaleString(Qt.locale(), 'f', 0)) }))
                    textRole: "text"; valueRole: "value"
                    enabled: !page.working
                    currentIndex: {
                        const i = levels.indexOf(Number(provGroup.modelData.threshold))
                        return i >= 0 ? i : levels.indexOf(95)
                    }
                    onActivated: backend.act("agent.accountThreshold", [provGroup.modelData.provider, currentValue], ["agentAccounts"])
                    Accessible.name: qsTr("Switch alert threshold")
                }
            }

            ButtonRow {
                label: qsTr("Add another %1 account").arg(provGroup.modelData.name || provGroup.modelData.provider)
                text: qsTr("Sign In…")
                onClicked: backend.act("agent.accountAdd", [provGroup.modelData.provider], ["agentAccounts"])
            }
        }
    }

    SettingsGroup {
        visible: page.providers.length > 0
        ButtonRow {
            label: qsTr("Copy accounts to another Anarchy machine")
            sublabel: qsTr("Transfer signed-in agent subscriptions over SSH")
            glyph: "\u{F04E6}"
            text: qsTr("Copy…")
            onClicked: copyDialog.open()
        }
    }

    // ---- Shared Agent Instructions ------------------------------------------
    SettingsGroup {
        title: qsTr("Agent Instructions")
        footer: qsTr("One shared ~/.agents/AGENTS.md file linked into every installed coding agent.")
        ButtonRow {
            label: "AGENTS.md"
            sublabel: page.info.instructionsExists ? qsTr("Global instructions for every coding agent") : qsTr("Not created yet")
            glyph: "\u{F0219}"
            text: qsTr("Edit…")
            onClicked: backend.act("agent.instructionsEdit", [])
        }
        ButtonRow {
            label: qsTr("Link to all agent harnesses")
            sublabel: qsTr("Connects Claude Code, Codex, Pi, OpenCode, and other harnesses to AGENTS.md")
            text: qsTr("Link Now")
            busy: backend.busy.indexOf("agent.instructionsLink") >= 0
            onClicked: backend.act("agent.instructionsLink", [], ["agentInfo"])
        }
    }

    DenDialog {
        id: renameDialog
        property string provider
        property string accountId
        property string currentLabel
        title: qsTr("Rename account")
        acceptText: qsTr("Save")
        canAccept: labelField.text.trim().length > 0
        onOpened: { labelField.text = currentLabel; labelField.forceActiveFocus(); labelField.selectAll() }
        onAccepted: backend.act("agent.accountRename", [provider, accountId, labelField.text.trim()], ["agentAccounts"])
        DenField {
            id: labelField
            Layout.fillWidth: true
            placeholderText: qsTr("Account name")
            onAccepted: if (renameDialog.canAccept) renameDialog.accept()
        }
    }

    DenDialog {
        id: copyDialog
        title: qsTr("Copy accounts to another machine")
        acceptText: qsTr("Copy")
        canAccept: hostField.text.trim().length > 0
        onOpened: { hostField.text = ""; hostField.forceActiveFocus() }
        onAccepted: backend.act("agent.accountCopy", [hostField.text.trim()])
        DenField {
            id: hostField
            Layout.fillWidth: true
            placeholderText: qsTr("name@host, as you'd type it for ssh")
            onAccepted: if (copyDialog.canAccept) copyDialog.accept()
        }
    }
}
