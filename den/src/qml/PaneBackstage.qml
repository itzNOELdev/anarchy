import QtQuick
import QtQuick.Layouts

// Backstage: what happens to apps nobody can see, what is never paused, the
// cores, and rules for single apps. Its panel on the bar has the rest: what
// every app does right now, and limits for one.
SettingsPage {
    id: page
    pane: "backstage"
    title: qsTr("Backstage")
    glyph: "\u{F205B}"
    glyphFamily: "reynard"
    heroSetting: "backstage.on"
    readonly property bool on: backend.values["backstage.on"] !== false
    tagline: !on ? qsTr("Every app always runs") : pauses(true) || pauses(false) ? qsTr("Slows down and pauses hidden apps") : slows ? qsTr("Slows down hidden apps") : qsTr("Leaves hidden apps alone")
    description: qsTr("What every app may use. Apps you aren't looking at wait backstage, and are back the moment you look at them.")
    lists: ["backstage", "apps"]
    settings: ["backstage.on", "backstage.plugged", "backstage.battery", "backstage.pauseAfter", "backstage.learn", "backstage.away",
        "backstage.notice", "backstage.sound", "backstage.microphone", "backstage.camera", "backstage.sharing", "backstage.downloads",
        "backstage.serving", "backstage.commands", "backstage.copied", "backstage.asked", "backstage.messages", "backstage.cores",
        "backstage.parkOnBattery", "backstage.memory"]

    readonly property var rules: backend.lists.backstage || []
    function mode(battery) { return backend.values[battery ? "backstage.battery" : "backstage.plugged"] || "" }
    function pauses(battery) { return mode(battery).indexOf("pause") >= 0 }
    readonly property bool slows: mode(true).indexOf("slow") >= 0 || mode(false).indexOf("slow") >= 0

    readonly property var hidden: [
        { value: "leave", text: qsTr("Leave them alone") },
        { value: "slow", text: qsTr("Slow them down") },
        { value: "slow-pause", text: qsTr("Slow, then pause") },
        { value: "pause", text: qsTr("Pause them") },
    ]
    readonly property var how: [
        { value: "usual", text: qsTr("Like any other") },
        { value: "leave", text: qsTr("Always full speed") },
        { value: "slow", text: qsTr("Slow it down") },
        { value: "slow-pause", text: qsTr("Slow, then pause") },
        { value: "pause", text: qsTr("Pause it") },
    ]

    function file(path) { return path ? "file://" + path : "" }
    // "2G" and "1536M", as they are kept.
    function size(text) {
        const megabytes = parseFloat(text) * (/g/i.test(text) ? 1024 : 1)
        return megabytes >= 1024 ? qsTr("%1 GB").arg((megabytes / 1024).toLocaleString(Qt.locale(), "f", megabytes % 1024 ? 1 : 0))
                                 : qsTr("%1 MB").arg(Math.round(megabytes))
    }
    function limits(rule) {
        const out = []
        if (rule.cores) out.push(rule.cores === "fast" ? qsTr("Fast cores") : rule.cores === "slow" ? qsTr("Slower cores") : qsTr("Chosen cores"))
        if (rule.priority) out.push(rule.priority === "high" ? qsTr("Higher priority") : qsTr("Lower priority"))
        if (rule.processor) out.push(qsTr("%1% of the processor at most").arg(parseInt(rule.processor)))
        if (rule.memory) out.push(qsTr("%1 of memory at most").arg(size(rule.memory)))
        return out.join(", ")
    }

    SettingsGroup {
        title: qsTr("Apps you can't see")
        ChoiceRow {
            label: qsTr("Plugged in")
            sublabel: qsTr("Slowed apps keep working, on the slower cores and with less priority")
            keywords: qsTr("hidden background slow pause freeze")
            setting: "backstage.plugged"
            options: page.hidden
        }
        ChoiceRow {
            label: qsTr("On battery")
            sublabel: qsTr("Low Power counts as battery too")
            keywords: qsTr("hidden background slow pause freeze saver")
            setting: "backstage.battery"
            options: page.hidden
        }
        ChoiceRow {
            visible: page.pauses(true) || page.pauses(false) || page.rules.some(r => (r.hidden || "").indexOf("pause") >= 0)
            label: qsTr("Pause after")
            sublabel: backend.values["backstage.learn"] === false ? "" : qsTr("Sooner or later for some, as you use them")
            keywords: qsTr("minutes time wait")
            setting: "backstage.pauseAfter"
            options: [1, 2, 5, 10, 15, 30, 60].map(m => ({ value: String(m), text: qsTr("%n minutes", "", m) }))
        }
        ToggleRow {
            id: learn
            label: qsTr("Learn from how I use each app")
            sublabel: qsTr("Waits longer for apps you keep coming back to")
            keywords: qsTr("habits privacy forget")
            setting: "backstage.learn"
        }
        ButtonRow {
            visible: backend.values["backstage.learn"] !== false
            label: qsTr("What it learned and saved")
            sublabel: qsTr("Kept on this computer only")
            text: qsTr("Forget")
            onClicked: backend.act("backstage.forget", [])
        }
        ChoiceRow {
            label: qsTr("Pause everything while I'm away")
            sublabel: qsTr("A minute after the screen is locked or off, except what is busy")
            keywords: qsTr("lock idle screen off")
            setting: "backstage.away"
            options: [
                { value: "battery", text: qsTr("On battery") },
                { value: "always", text: qsTr("Always") },
                { value: "never", text: qsTr("Never") },
            ]
        }
        ToggleRow {
            label: qsTr("Tell me when a hidden app uses a lot")
            keywords: qsTr("notification warn busy")
            setting: "backstage.notice"
        }
    }

    SettingsGroup {
        title: qsTr("Never pause while")
        ToggleRow { setting: "backstage.sound"; label: qsTr("Playing sound"); keywords: qsTr("music audio video") }
        ToggleRow { setting: "backstage.microphone"; label: qsTr("Using the microphone"); keywords: qsTr("call recording") }
        ToggleRow { setting: "backstage.camera"; label: qsTr("Using the camera"); keywords: qsTr("call video") }
        ToggleRow { setting: "backstage.sharing"; label: qsTr("Sharing the screen"); keywords: qsTr("call meeting recording") }
        ToggleRow { setting: "backstage.downloads"; label: qsTr("Downloading"); keywords: qsTr("upload network") }
        ToggleRow { setting: "backstage.serving"; label: qsTr("Other apps use it"); sublabel: qsTr("VPNs, proxies and local servers"); keywords: qsTr("vpn proxy server") }
        ToggleRow { setting: "backstage.commands"; label: qsTr("A command, build or agent is running in it"); keywords: qsTr("terminal agent build editor") }
        ToggleRow { setting: "backstage.copied"; label: qsTr("It holds what I copied"); keywords: qsTr("clipboard paste") }
        ToggleRow { setting: "backstage.asked"; label: qsTr("It keeps the computer awake"); keywords: qsTr("inhibit video presentation") }
    }

    SettingsGroup {
        title: qsTr("Chat apps")
        ToggleRow {
            setting: "backstage.messages"
            label: qsTr("Messages arrive on time")
            sublabel: qsTr("Paused chat apps wake for a moment every second")
            keywords: qsTr("discord slack signal telegram whatsapp notifications")
        }
    }

    SettingsGroup {
        title: qsTr("Processor and memory")
        ChoiceRow {
            label: qsTr("Cores")
            sublabel: qsTr("Quiet parks the fast ones, Focus keeps them for the app in use")
            keywords: qsTr("processor cpu fast slow performance efficiency silent fan")
            setting: "backstage.cores"
            options: [
                { value: "all", text: qsTr("All cores") },
                { value: "quiet", text: qsTr("Quiet") },
                { value: "focus", text: qsTr("Focus") },
            ]
        }
        ToggleRow {
            setting: "backstage.parkOnBattery"
            label: qsTr("Park the fast cores on battery")
            keywords: qsTr("processor cpu save energy")
        }
        ChoiceRow {
            label: qsTr("Hand back memory of paused apps")
            sublabel: qsTr("It is read back when you return to them, which takes a moment")
            keywords: qsTr("ram swap")
            setting: "backstage.memory"
            options: [
                { value: "short", text: qsTr("When it runs short") },
                { value: "always", text: qsTr("Always") },
                { value: "never", text: qsTr("Never") },
            ]
        }
    }

    SettingsGroup {
        title: qsTr("Apps with their own rule")
        footer: qsTr("Games, recorders, video editors, virtual machines and password managers always run at full speed. Click an app in Backstage's panel on the bar for its cores, priority and limits.")
        Repeater {
            model: page.rules
            delegate: SettingRow {
                id: rule
                required property var modelData
                label: modelData.name
                sublabel: page.limits(modelData)
                iconSource: page.file(modelData.iconFile)
                glyph: iconSource.length > 0 ? "" : "\u{F0614}"
                ChoiceBox {
                    model: page.how
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: page.how.findIndex(h => h.value === (rule.modelData.hidden || "usual"))
                    onActivated: backend.act("backstage.rule", [rule.modelData.app, currentValue], ["backstage"])
                    Accessible.name: rule.label
                }
                DenButton {
                    glyph: "\u{F01B4}"
                    bordered: false
                    tooltip: qsTr("Remove")
                    onClicked: backend.act("backstage.reset", [rule.modelData.app], ["backstage"])
                }
            }
        }
        SettingRow {
            label: qsTr("Another app")
            ChoiceBox {
                id: app
                maxWidth: Math.round(240 * ui.scale)
                model: (backend.lists.apps || []).filter(a => !page.rules.some(r => r.app === a.id || r.name === a.name))
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose an app")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("App to make a rule for")
            }
            DenButton {
                text: qsTr("Add")
                enabled: app.currentIndex >= 0
                onClicked: { backend.act("backstage.rule", [app.currentValue, "leave"], ["backstage"]); app.currentIndex = -1 }
            }
        }
    }
}
