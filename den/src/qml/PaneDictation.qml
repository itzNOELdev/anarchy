import QtQuick
import QtQuick.Layouts

// Dictation: whether it is on, and the model that turns speech into text.
SettingsPage {
    id: page
    pane: "dictation"
    title: qsTr("Dictation")
    glyph: "\u{F036C}"
    heroSetting: "dictation.enabled"
    tagline: backend.values["dictation.enabled"] === false ? qsTr("Off") : page.names[page.current] || ""
    description: qsTr("Type by talking, in any app. What you say never leaves this computer.")
    lists: ["dictation", "dictationWords"]
    // A download announces its start and end, but not how far it is.
    pollMs: page.models.some(m => m.downloading) ? 1000 : 0

    readonly property var models: backend.lists.dictation || []
    readonly property string current: backend.values["dictation.model"] || ""
    readonly property var names: ({ tiny: qsTr("Tiny"), light: qsTr("Light"), medium: qsTr("Medium"), high: qsTr("High"), max: qsTr("Max"), custom: qsTr("Your own model") })
    readonly property var languages: ({
        tiny: qsTr("English"),
        light: qsTr("English"),
        medium: qsTr("English"),
        high: qsTr("25 European languages, whichever you speak"),
        max: qsTr("14 languages, with Arabic, Chinese, Japanese and Korean")
    })
    // The smallest model that understands the system's language, when the one
    // in use doesn't.
    readonly property var suggested: {
        const inUse = models.find(m => m.tier === current)
        return inUse && !inUse.understands ? models.find(m => m.understands && !m.needsVoxtype) : undefined
    }

    function size(bytes) {
        return bytes >= 1e9 ? qsTr("%1 GB").arg((bytes / 1e9).toLocaleString(Qt.locale(), 'f', bytes % 1e9 ? 1 : 0))
                            : qsTr("%1 MB").arg((bytes / 1e6).toLocaleString(Qt.locale(), 'f', 0))
    }

    SettingsGroup {
        title: qsTr("Accuracy")
        footer: page.suggested ? qsTr("%1 doesn't understand your system's language. %2 does.").arg(page.names[page.current]).arg(page.names[page.suggested.tier])
                               : qsTr("A better model makes fewer mistakes, and uses more memory while you dictate.")
        Repeater {
            model: page.models
            delegate: SettingRow {
                id: modelRow
                required property var modelData
                readonly property string tier: modelData.tier
                readonly property bool inUse: tier === page.current
                readonly property int percent: Math.floor(100 * modelData.downloaded / modelData.bytes)
                label: page.names[tier]
                sublabel: modelData.needsVoxtype ? qsTr("Needs Voxtype %1, which comes with a system update").arg(modelData.needsVoxtype)
                        : page.languages[tier] + "\n" + (modelData.included ? qsTr("Included") : page.size(modelData.bytes))
                          + " · " + qsTr("%1 of memory").arg(page.size(modelData.memory))
                dimmed: !!modelData.needsVoxtype
                busy: backend.busy.indexOf("dictation.model") >= 0 && !inUse && modelData.installed

                Text {
                    visible: modelRow.modelData.downloading
                    text: qsTr("%1%").arg(modelRow.percent.toLocaleString(Qt.locale(), 'f', 0))
                    color: ui.muted
                    font.family: ui.font
                    font.pixelSize: ui.small
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    visible: modelRow.modelData.downloading
                    width: ui.s(90)
                    height: ui.s(4)
                    radius: Math.min(height / 2, theme.radius)
                    color: ui.alpha(ui.fg, 0.2)
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        width: parent.width * modelRow.percent / 100
                        height: parent.height
                        radius: parent.radius
                        color: ui.accent
                    }
                }
                DenButton {
                    visible: modelRow.modelData.downloading
                    text: qsTr("Cancel")
                    onClicked: backend.act("dictation.cancel", [modelRow.tier], ["dictation"])
                }
                DenButton {
                    visible: !modelRow.modelData.downloading && !modelRow.modelData.included
                             && (modelRow.modelData.installed || modelRow.modelData.downloaded > 0)
                    text: qsTr("Remove")
                    onClicked: { ask.target = modelRow.tier; ask.open() }
                }
                DenButton {
                    visible: !modelRow.modelData.downloading && !modelRow.modelData.needsVoxtype
                    text: modelRow.inUse ? qsTr("In Use")
                        : modelRow.modelData.installed || modelRow.modelData.included ? qsTr("Use")
                        : modelRow.modelData.downloaded > 0 ? qsTr("Resume") : qsTr("Download")
                    selected: modelRow.inUse
                    enabled: !modelRow.inUse
                    onClicked: backend.set("dictation.model", modelRow.tier)
                }
            }
        }
        InfoRow {
            visible: page.current === "custom"
            label: page.names.custom
            value: qsTr("Chosen in Voxtype")
        }
    }

    // Voxtype's own settings have this for a model chosen there.
    SettingsGroup {
        visible: page.current !== "custom"
        title: qsTr("Performance")
        ChoiceRow {
            setting: "dictation.device"
            label: qsTr("Run on")
            sublabel: page.models.some(m => m.tier === page.current && m.cpuOnly) ? qsTr("%1 always runs on the processor").arg(page.names[page.current])
                    : value === "gpu" ? qsTr("Uses video memory while you dictate")
                    : qsTr("A graphics card can be faster, most of all for Max")
            options: [
                { value: "cpu", text: qsTr("Processor") },
                { value: "gpu", text: qsTr("Graphics card") }
            ]
        }
    }

    SettingsGroup {
        title: qsTr("While you talk")
        ChoiceRow {
            setting: "dictation.music"
            label: qsTr("Music and videos")
            sublabel: value === "keep" ? qsTr("The microphone may hear them too") : qsTr("They come back when you stop talking")
            options: [
                { value: "pause", text: qsTr("Pause") },
                { value: "lower", text: qsTr("Turn down") },
                { value: "keep", text: qsTr("Keep playing") }
            ]
        }
    }

    SettingsGroup {
        title: qsTr("Names and words")
        footer: qsTr("Dictation spells these your way. If it still gets one wrong, add it again with what it types instead.")
        Repeater {
            model: backend.lists.dictationWords || []
            delegate: SettingRow {
                id: wordRow
                required property var modelData
                label: modelData.word
                sublabel: modelData.heard ? qsTr("Instead of “%1”").arg(modelData.heard) : ""
                busy: backend.busy.indexOf("dictation.removeWord") >= 0
                DenButton {
                    text: qsTr("Remove")
                    Accessible.name: qsTr("Remove “%1”").arg(wordRow.label)
                    onClicked: backend.act("dictation.removeWord", [wordRow.modelData.word], ["dictationWords"])
                }
            }
        }
        SettingRow {
            id: newWord
            readonly property real fieldWidth: Math.max(ui.s(90), Math.min(ui.s(150), (controlRoom - addWord.width - ui.s(16)) / 2))
            function add() {
                if (!busy && word.text.trim().length > 0)
                    backend.act("dictation.addWord", [word.text.trim(), heard.text.trim()], ["dictationWords"])
            }
            label: qsTr("Add a word")
            busy: backend.busy.indexOf("dictation.addWord") >= 0
            DenField {
                id: word
                width: newWord.fieldWidth
                placeholderText: "Reynard"
                onAccepted: newWord.add()
                Accessible.name: qsTr("Name or word")
            }
            DenField {
                id: heard
                width: newWord.fieldWidth
                placeholderText: qsTr("Typed instead")
                onAccepted: newWord.add()
                Accessible.name: qsTr("What dictation types instead, if it gets the word wrong")
            }
            DenButton {
                id: addWord
                text: qsTr("Add")
                enabled: !newWord.busy && word.text.trim().length > 0
                onClicked: newWord.add()
            }
            Connections {
                target: backend
                function onActionFinished(action, error) {
                    if (action === "dictation.addWord" && error.length === 0) {
                        word.text = ""
                        heard.text = ""
                    }
                }
            }
        }
    }

    SettingsGroup {
        title: qsTr("Keys")
        InfoRow { label: qsTr("Talk while held"); value: qsTr("Right Alt") }
        InfoRow { label: qsTr("Start and stop"); value: "Alt + Space" }
    }

    SettingsGroup {
        title: qsTr("Advanced")
        ButtonRow {
            label: qsTr("Voxtype's own settings")
            sublabel: qsTr("More models and languages, and how text is typed")
            text: qsTr("Open")
            onClicked: backend.act("launch", ["voxtypeConfig"])
        }
    }

    DenDialog {
        id: ask
        property string target
        title: qsTr("Remove “%1”?").arg(page.names[target] || "")
        acceptText: qsTr("Remove")
        onAccepted: backend.act("dictation.remove", [target], ["dictation"])
        Text {
            Layout.fillWidth: true
            text: ask.target === page.current ? qsTr("Dictation goes back to Medium. You can download this model again.")
                                              : qsTr("You can download it again.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
