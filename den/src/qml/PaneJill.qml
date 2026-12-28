import QtQuick
import QtQuick.Layouts

// Jill: whether the assistant is on, who she thinks with, talking, her voice,
// privacy, memory, schedules, and task history.
SettingsPage {
    id: page
    pane: "jill"
    title: qsTr("Jill")
    glyph: "\u{F2045}"
    glyphFamily: "anarchy"
    heroSetting: "jill.enabled"
    tagline: backend.values["jill.enabled"] === false ? qsTr("Off")
           : page.installed && page.names[page.current] ? page.names[page.current]
           : qsTr("Experimental")
    description: qsTr("An assistant that asks before changing anything and thinks with your own AI agent. Experimental.")
    lists: ["jill", "jillSettings"]
    // A download announces its start and end, but not how far it is.
    pollMs: page.downloading || page.starting ? 1000 : 0

    readonly property var voice: backend.lists.jill || ({})
    readonly property var kept: backend.lists.jillSettings || ({})
    readonly property var agents: kept.agents || []
    readonly property var agentOptions: agents.map(a => ({ value: a.id, text: a.name }))
    readonly property var agentNames: {
        const map = {}
        for (const a of agents) map[a.id] = a.name
        return map
    }
    readonly property var allMemories: kept.memories || []
    property string selectedAgent: ""
    readonly property var memoryAgents: {
        const seen = {}
        const out = [{ value: "", text: qsTr("All agents") }]
        for (const m of allMemories) {
            const id = String(m.agent || "")
            if (id && !seen[id]) {
                seen[id] = true
                out.push({ value: id, text: agentNames[id] || id })
            }
        }
        return out
    }
    readonly property var memories: {
        const needle = memorySearch.text.trim().toLowerCase()
        const who = page.selectedAgent && page.memoryAgents.some(o => o.value === page.selectedAgent)
            ? page.selectedAgent : ""
        return allMemories.filter(m => {
            if (who && String(m.agent || "") !== who) return false
            if (!needle) return true
            return String(m.text || "").toLowerCase().indexOf(needle) >= 0
                || String(m.agent || "").toLowerCase().indexOf(needle) >= 0
                || String(m.kind || "").toLowerCase().indexOf(needle) >= 0
                || page.dateText(m.made).indexOf(needle) >= 0
        })
    }
    readonly property var jobs: kept.jobs || []
    readonly property var bytes: kept.bytes || ({})
    readonly property bool memoryBusy: ["jill.memoryDelete", "jill.memoryClear"].some(a => backend.busy.indexOf(a) >= 0)
    readonly property bool jobsBusy: ["jill.jobPause", "jill.jobResume", "jill.jobDelete"].some(a => backend.busy.indexOf(a) >= 0)
    readonly property bool installed: !!voice.installed
    readonly property bool downloading: !!voice.downloading
    readonly property string current: backend.values["jill.voice"] || ""
    readonly property var voices: voice.voices || ["hazel", "ivy", "juniper", "willow", "olive"]
    readonly property var names: ({
        hazel: qsTr("Hazel"),
        ivy: qsTr("Ivy"),
        juniper: qsTr("Juniper"),
        willow: qsTr("Willow"),
        olive: qsTr("Olive")
    })
    readonly property int percent: voice.bytes > 0 ? Math.min(100, Math.floor(100 * (voice.downloaded || 0) / voice.bytes)) : 0
    // Keeps polling briefly after starting a detached download, before its lock exists.
    property bool starting: false
    onVoiceChanged: if (voice.downloading || voice.installed) starting = false

    Connections {
        target: backend
        function onActionFinished(action, error) {
            if (action === "jill.download" && error)
                page.starting = false
        }
    }
    Timer {
        interval: 5000
        running: page.starting
        onTriggered: page.starting = false
    }

    function size(bytes) {
        const n = Number(bytes) || 0
        if (n >= 1e9) return qsTr("%1 GB").arg((n / 1e9).toLocaleString(Qt.locale(), 'f', n % 1e9 ? 1 : 0))
        if (n >= 1e6) return qsTr("%1 MB").arg((n / 1e6).toLocaleString(Qt.locale(), 'f', 0))
        if (n >= 1e3) return qsTr("%1 KB").arg((n / 1e3).toLocaleString(Qt.locale(), 'f', 0))
        return qsTr("%1 B").arg(n.toLocaleString(Qt.locale(), 'f', 0))
    }

    function dateText(epoch) {
        const s = Number(epoch) || 0
        if (s <= 0) return ""
        return new Date(s * 1000).toLocaleDateString(Qt.locale(), Locale.ShortFormat)
    }

    SettingsGroup {
        title: qsTr("Thinking")
        SettingRow {
            label: qsTr("Agent")
            sublabel: page.agentOptions.length === 0 ? qsTr("No supported agent is installed") : ""
            busy: backend.busy.indexOf("jill.agent") >= 0
            ChoiceBox {
                enabled: page.agentOptions.length > 0
                model: page.agentOptions
                textRole: "text"
                valueRole: "value"
                placeholder: qsTr("Choose an agent")
                currentIndex: {
                    const id = backend.values["jill.agent"] || page.kept.agent || ""
                    return page.agentOptions.findIndex(o => o.value === id)
                }
                onActivated: {
                    const chosen = currentValue
                    backend.set("jill.agent", chosen)
                    currentIndex = Qt.binding(() => {
                        const id = backend.values["jill.agent"] || page.kept.agent || ""
                        return page.agentOptions.findIndex(o => o.value === id)
                    })
                }
                Accessible.name: qsTr("Agent")
            }
        }
        ChoiceRow {
            setting: "jill.ask"
            label: qsTr("When to ask")
            sublabel: qsTr("Deleting for good, sending, paying, and admin actions always ask.")
            options: [
                { value: "major", text: qsTr("Major actions") },
                { value: "strict", text: qsTr("Every change") },
                { value: "loose", text: qsTr("Only what can't be undone") }
            ]
        }
    }

    SettingsGroup {
        title: qsTr("Talking")
        ToggleRow {
            setting: "jill.wake"
            label: qsTr("Answer to “Hey Jill”")
            sublabel: qsTr("Keeps the microphone on while Jill is on. What it hears never leaves this computer, and she doesn't answer while the screen is locked.")
        }
        ToggleRow {
            setting: "jill.keepListening"
            label: qsTr("Keep listening between turns")
            sublabel: qsTr("Off ends a hands-free conversation after one request, unless a question is open.")
        }
        ToggleRow {
            setting: "jill.approveAloud"
            label: qsTr("Approve by voice")
            sublabel: qsTr("When off, a spoken yes never allows an action. A spoken no still counts.")
        }
        InfoRow { label: qsTr("Open and close"); value: qsTr("Tap the Copilot key") }
        InfoRow { label: qsTr("Ask one question"); value: qsTr("Hold the Copilot key") }
        InfoRow { label: qsTr("Talk hands-free"); value: qsTr("Tap the Copilot key twice") }
        InfoRow { label: qsTr("Open without a Copilot key"); value: "Super + Ctrl + J" }
    }

    SettingsGroup {
        title: qsTr("Voice")

        SettingRow {
            visible: !page.installed
            label: qsTr("Voice download")
            sublabel: [page.voice.name || "Supertonic 3", page.voice.bytes > 0 ? page.size(page.voice.bytes) : ""].filter(s => s.length > 0).join(" · ")
            busy: page.starting && !page.downloading

            Text {
                visible: page.downloading
                text: qsTr("%1%").arg(page.percent.toLocaleString(Qt.locale(), 'f', 0))
                color: ui.muted
                font.family: ui.font
                font.pixelSize: ui.small
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
            }
            Rectangle {
                visible: page.downloading
                width: ui.s(90)
                height: ui.s(4)
                radius: Math.min(height / 2, theme.radius)
                color: ui.alpha(ui.fg, 0.2)
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    width: parent.width * page.percent / 100
                    height: parent.height
                    radius: parent.radius
                    color: ui.accent
                }
            }
            DenButton {
                visible: page.downloading
                text: qsTr("Cancel")
                onClicked: {
                    page.starting = false
                    backend.act("jill.cancel", [], ["jill"])
                }
            }
            DenButton {
                visible: !page.downloading
                text: page.voice.downloaded > 0 ? qsTr("Resume") : qsTr("Download")
                enabled: page.voice.bytes > 0 && !page.starting
                onClicked: licenseDialog.open()
            }
        }

        SettingRow {
            visible: page.installed
            label: qsTr("Voice")
            busy: backend.busy.indexOf("jill.voice") >= 0

            DenButton {
                text: qsTr("Listen")
                enabled: page.current.length > 0
                onClicked: backend.act("jill.hear", [page.current])
            }
            ChoiceBox {
                model: page.voices.map(id => ({ value: id, text: page.names[id] || id }))
                textRole: "text"
                valueRole: "value"
                currentIndex: page.voices.indexOf(page.current)
                onActivated: {
                    backend.set("jill.voice", currentValue)
                    currentIndex = Qt.binding(() => page.voices.indexOf(page.current))
                }
                Accessible.name: qsTr("Voice")
            }
        }

        ChoiceRow {
            setting: "jill.speak"
            label: qsTr("Answer aloud")
            options: [
                { value: "talked", text: qsTr("When I talk to her") },
                { value: "always", text: qsTr("Always") },
                { value: "never", text: qsTr("Never") }
            ]
        }

        ButtonRow {
            visible: page.installed
            label: qsTr("Voice download")
            sublabel: [page.voice.name || "Supertonic 3", page.voice.bytes > 0 ? page.size(page.voice.bytes) : ""].filter(s => s.length > 0).join(" · ")
            text: qsTr("Remove")
            onClicked: removeDialog.open()
        }
    }

    SettingsGroup {
        title: qsTr("Privacy")
        ToggleRow {
            setting: "jill.screen"
            label: qsTr("See my screen")
            sublabel: qsTr("She looks only when a request needs it, and never at a password manager. What she sees goes to the AI agent she thinks with.")
        }
        ToggleRow {
            setting: "jill.hands"
            label: qsTr("Use my mouse and keyboard")
            sublabel: qsTr("Works only while she can see the screen. She asks first, a border shows while she has them, and Esc or moving the mouse takes them back. She never types in a terminal or a password window.")
        }
    }

    SettingsGroup {
        title: qsTr("Memory")
        ToggleRow {
            setting: "jill.memory"
            label: qsTr("Remember things about you")
            sublabel: qsTr("When off, she doesn't save, search, or read memories.")
        }
        ToggleRow {
            setting: "jill.memoryAsk"
            label: qsTr("Ask before saving her ideas")
            sublabel: qsTr("What you ask her to remember saves without asking.")
        }
        SettingRow {
            visible: page.allMemories.length > 0
            label: qsTr("Saved memories")
            DenField {
                id: memorySearch
                width: Math.round(180 * ui.scale)
                placeholderText: qsTr("Search")
                Accessible.name: qsTr("Search memories")
            }
            ChoiceBox {
                id: memoryAgent
                maxWidth: Math.round(150 * ui.scale)
                model: page.memoryAgents
                textRole: "text"
                valueRole: "value"
                currentIndex: {
                    const i = page.memoryAgents.findIndex(o => o.value === page.selectedAgent)
                    return i >= 0 ? i : 0
                }
                onActivated: page.selectedAgent = String(currentValue || "")
                Accessible.name: qsTr("Filter by agent")
            }
        }
        SettingRow {
            visible: page.memories.length === 0
            dimmed: true
            label: page.allMemories.length === 0 ? qsTr("Nothing saved yet.") : qsTr("No memories match.")
        }
        Repeater {
            model: page.memories
            delegate: SettingRow {
                required property var modelData
                readonly property string who: page.agentNames[modelData.agent] || String(modelData.agent || "")
                label: String(modelData.text || "")
                sublabel: [page.dateText(modelData.made), who].filter(s => s.length > 0).join(" · ")
                DenButton {
                    glyph: "\u{F01B4}"
                    bordered: false
                    enabled: !page.memoryBusy
                    tooltip: qsTr("Delete")
                    onClicked: backend.act("jill.memoryDelete", [String(modelData.id)], ["jillSettings"])
                }
            }
        }
        ButtonRow {
            visible: page.memories.length > 0 && page.memories.length < page.allMemories.length
            label: qsTr("Delete the memories shown")
            text: qsTr("Delete")
            busy: page.memoryBusy
            onClicked: {
                forgetShownDialog.ids = page.memories.map(m => String(m.id))
                forgetShownDialog.open()
            }
        }
        InfoRow {
            label: qsTr("Storage used")
            value: qsTr("%1 · %2 backups").arg(page.size(page.bytes.memory)).arg(page.size(page.bytes.backups))
        }
        ButtonRow {
            label: qsTr("Export to Markdown")
            text: qsTr("Export")
            busy: backend.busy.indexOf("jill.memoryExport") >= 0
            onClicked: backend.act("jill.memoryExport", [])
        }
        ButtonRow {
            label: qsTr("Forget everything")
            text: qsTr("Forget")
            busy: backend.busy.indexOf("jill.memoryClear") >= 0
            enabled: page.allMemories.length > 0
            onClicked: forgetAllDialog.open()
        }
    }

    SettingsGroup {
        title: qsTr("Schedules")
        footer: page.jobs.length === 0 ? qsTr("Nothing scheduled yet.") : ""
        Repeater {
            model: page.jobs
            delegate: SettingRow {
                required property var modelData
                readonly property bool paused: !!modelData.paused
                label: String(modelData.title || modelData.id || "")
                sublabel: [String(modelData.when || ""), paused ? qsTr("Paused") : "", String(modelData.last_result || "")]
                    .filter(s => s.length > 0).join(" · ")
                DenButton {
                    text: paused ? qsTr("Resume") : qsTr("Pause")
                    bordered: false
                    enabled: !page.jobsBusy
                    onClicked: backend.act(paused ? "jill.jobResume" : "jill.jobPause",
                                           [String(modelData.id)], ["jillSettings"])
                }
                DenButton {
                    glyph: "\u{F01B4}"
                    bordered: false
                    enabled: !page.jobsBusy
                    tooltip: qsTr("Delete")
                    onClicked: backend.act("jill.jobDelete", [String(modelData.id)], ["jillSettings"])
                }
            }
        }
    }

    SettingsGroup {
        title: qsTr("History")
        footer: qsTr("Clearing Jill's data does not clear the AI company's copies or the agent's own logs.")
        ChoiceRow {
            setting: "jill.historyDays"
            label: qsTr("Keep task history")
            options: [
                { value: 30, text: qsTr("30 days") },
                { value: 90, text: qsTr("90 days") },
                { value: 365, text: qsTr("1 year") },
                { value: 0, text: qsTr("Always") }
            ]
        }
        InfoRow {
            label: qsTr("Storage used")
            value: qsTr("%1 · %2 undo copies").arg(page.size(page.bytes.history)).arg(page.size(page.bytes.undo))
        }
        ButtonRow {
            label: qsTr("Clear history")
            text: qsTr("Clear")
            busy: backend.busy.indexOf("jill.historyClear") >= 0
            onClicked: clearHistoryDialog.open()
        }
    }

    DenDialog {
        id: licenseDialog
        title: qsTr("Download Jill's voice?")
        acceptText: qsTr("Agree and download")
        onAccepted: {
            page.starting = true
            backend.act("jill.download", [], ["jill"])
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("Jill speaks with %1 by Supertone, a download of %2 that then runs on this computer.")
                  .arg(page.voice.name || "Supertonic 3")
                  .arg(page.size(page.voice.bytes || 0))
            horizontalAlignment: Text.AlignLeft
            color: ui.fg
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("Its license, %1, limits harmful uses, such as harming or deceiving people.")
                  .arg(page.voice.license || "BigScience Open RAIL-M")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        DenButton {
            visible: String(page.voice.licenseUrl || "").indexOf("https://") === 0
            text: qsTr("Read license")
            onClicked: Qt.openUrlExternally(page.voice.licenseUrl)
        }
    }

    DenDialog {
        id: removeDialog
        title: qsTr("Remove Jill's voice?")
        acceptText: qsTr("Remove")
        onAccepted: backend.act("jill.remove", [], ["jill", "jillSettings"])
        Text {
            Layout.fillWidth: true
            text: qsTr("You can download it again.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    DenDialog {
        id: forgetAllDialog
        title: qsTr("Forget everything?")
        acceptText: qsTr("Forget everything")
        onAccepted: backend.act("jill.memoryClear", [], ["jillSettings"])
        Text {
            Layout.fillWidth: true
            text: qsTr("Every saved memory and its backup copies will be deleted. The log keeps only that it happened.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    DenDialog {
        id: forgetShownDialog
        // Fixed when it opens, so what arrives meanwhile isn't deleted unseen.
        property var ids: []
        title: qsTr("Delete the memories shown?")
        acceptText: qsTr("Delete")
        onAccepted: backend.act("jill.memoryDelete", ids, ["jillSettings"])
        Text {
            Layout.fillWidth: true
            text: qsTr("Memories to delete, with their backup copies: %1").arg(forgetShownDialog.ids.length)
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    DenDialog {
        id: clearHistoryDialog
        title: qsTr("Clear task history?")
        acceptText: qsTr("Clear history")
        onAccepted: backend.act("jill.historyClear", [], ["jillSettings"])
        Text {
            Layout.fillWidth: true
            text: qsTr("Past conversations, action logs, and undo copies will be deleted.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
