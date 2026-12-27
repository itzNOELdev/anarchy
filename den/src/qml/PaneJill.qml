import QtQuick
import QtQuick.Layouts

// Jill: whether the assistant is on, her voice, keys, and screen access.
SettingsPage {
    id: page
    pane: "jill"
    title: qsTr("Jill")
    glyph: "\u{F0B79}"
    heroSetting: "jill.enabled"
    tagline: backend.values["jill.enabled"] === false ? qsTr("Off")
           : page.installed && page.names[page.current] ? page.names[page.current]
           : qsTr("Experimental")
    description: qsTr("An assistant that asks before changing anything and thinks with your own AI agent. Experimental.")
    lists: ["jill"]
    // A download announces its start and end, but not how far it is.
    pollMs: page.downloading || page.starting ? 1000 : 0

    readonly property var voice: backend.lists.jill || ({})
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
        return bytes >= 1e9 ? qsTr("%1 GB").arg((bytes / 1e9).toLocaleString(Qt.locale(), 'f', bytes % 1e9 ? 1 : 0))
                            : qsTr("%1 MB").arg((bytes / 1e6).toLocaleString(Qt.locale(), 'f', 0))
    }

    SettingsGroup {
        title: qsTr("Voice")

        SettingRow {
            visible: !page.installed
            label: page.voice.name || qsTr("Supertonic 3")
            sublabel: page.voice.bytes > 0 ? page.size(page.voice.bytes) : ""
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

        Repeater {
            model: page.installed ? page.voices : []
            delegate: SettingRow {
                id: voiceRow
                required property var modelData
                readonly property string name: String(modelData)
                readonly property bool inUse: name === page.current
                label: page.names[name] || name
                busy: backend.busy.indexOf("jill.voice") >= 0 && !inUse

                DenButton {
                    text: qsTr("Listen")
                    onClicked: backend.act("jill.hear", [voiceRow.name])
                }
                DenButton {
                    text: voiceRow.inUse ? qsTr("In Use") : qsTr("Use")
                    selected: voiceRow.inUse
                    enabled: !voiceRow.inUse
                    onClicked: backend.set("jill.voice", voiceRow.name)
                }
            }
        }

        ButtonRow {
            visible: page.installed
            label: page.voice.name || qsTr("Supertonic 3")
            sublabel: page.voice.bytes > 0 ? page.size(page.voice.bytes) : ""
            text: qsTr("Remove")
            onClicked: removeDialog.open()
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
    }

    SettingsGroup {
        title: qsTr("Keys")
        InfoRow { label: qsTr("Open and close"); value: qsTr("Tap the Copilot key") }
        InfoRow { label: qsTr("Ask one question"); value: qsTr("Hold the Copilot key") }
        InfoRow { label: qsTr("Talk hands-free"); value: qsTr("Tap the Copilot key twice") }
        InfoRow { label: qsTr("Open without a Copilot key"); value: "Super + Ctrl + J" }
    }

    SettingsGroup {
        title: qsTr("Hey Jill")
        ToggleRow {
            setting: "jill.wake"
            label: qsTr("Answer to “Hey Jill”")
            sublabel: qsTr("Keeps the microphone on while Jill is on. What it hears never leaves this computer, and she doesn't answer while the screen is locked.")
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

    DenDialog {
        id: licenseDialog
        title: qsTr("Download %1?").arg(page.voice.name || "Supertonic 3")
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
        title: qsTr("Remove %1?").arg(page.voice.name || "Supertonic 3")
        acceptText: qsTr("Remove")
        onAccepted: backend.act("jill.remove", [], ["jill"])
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
}
