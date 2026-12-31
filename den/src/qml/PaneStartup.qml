import QtQuick
import QtQuick.Layouts

// What is open when you log in: the last session, what always opens, rules for
// single apps, and sessions kept under a name.
SettingsPage {
    id: page
    configFiles: ["autostart"]
    pane: "startup"
    title: qsTr("Startup")
    glyph: "\u{F0459}"
    tagline: saving === "off" || backend.values["startup.session"] === "never" ? qsTr("Starts fresh")
             : backend.values["startup.session"] === "ask" ? qsTr("Asks whether to continue")
             : backend.values["startup.session"] === "offer" ? qsTr("Offers to continue") : qsTr("Continues where you left off")
    description: qsTr("What is open when you log in. The desktop shows once everything is in place.")
    lists: ["loginItems", "sessions", "apps"]
    settings: ["startup.session", "startup.fresh", "startup.commands", "startup.saving"]

    readonly property var items: (backend.lists.loginItems || {}).managed || []
    readonly property var fromFile: (backend.lists.loginItems || {}).fromFile || []
    readonly property var sessions: backend.lists.sessions || ({})
    readonly property var saved: sessions.saved || []
    readonly property var earlier: sessions.earlier || []
    readonly property var ruled: (sessions.apps || []).filter(a => a.kind === "app" && a.how !== "open")
    readonly property var stuck: (sessions.apps || []).filter(a => !a.reopens && a.how === "open")
    // These could be anything, so each needs a yes.
    readonly property var unknown: (sessions.apps || []).filter(a => a.kind !== "app")
    readonly property var logins: [{ name: "", text: saving === "manual" ? qsTr("The last one I saved") : qsTr("The last one") }].concat(saved.map(s => ({ name: s.name, text: s.name })))
    readonly property var rules: [
        { value: "never", text: qsTr("Never reopens, never kept") },
        { value: "quiet", text: qsTr("Reopens, not waited for") },
    ]

    readonly property string commands: backend.values["startup.commands"] || "off"
    readonly property string saving: backend.values["startup.saving"] || "automatic"
    readonly property bool opens: saving !== "off" && backend.values["startup.session"] !== "never"
    readonly property bool replays: commands !== "off"
    readonly property var dangers: [
        { does: "./cleanup.sh", then: qsTr("Deletes again, with files you made since") },
        { does: "rsync --delete work/ backup/", then: qsTr("Overwrites the backup a second time") },
        { does: "pg_restore --clean shop.dump", then: qsTr("Puts old data over what was added since") },
        { does: "npm publish", then: qsTr("Sends something out once more") },
    ]

    readonly property var dares: [
        { does: "rm -rf build/", then: qsTr("Deletes again, whatever is there by now") },
        { does: "sudo dd if=image of=/dev/sda", then: qsTr("Writes over that disk, which may be another one by then") },
        { does: "mysql --password=… < old.sql", then: qsTr("Puts old data back, and the password is kept as you typed it") },
    ]

    function file(path) { return path ? "file://" + path : "" }
    function size(session) {
        return qsTr("%1 on %2").arg(qsTr("%n apps", "", session.apps.length)).arg(qsTr("%n workspaces", "", session.workspaces))
    }
    function when(session) {
        const date = new Date(session.saved * 1000), now = new Date()
        const time = date.toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
        if (date.toDateString() === now.toDateString()) return qsTr("Until today at %1").arg(time)
        return qsTr("Until %1 at %2").arg(date.toLocaleDateString(Qt.locale(), now - date < 6 * 86400000 ? "dddd" : "d MMMM")).arg(time)
    }
    function names(session) { return session.apps.map(a => a.name).join(", ") }

    component Remove: DenButton { glyph: "\u{F01B4}"; bordered: false; tooltip: qsTr("Remove") }

    SettingsGroup {
        title: qsTr("My session")
        footer: page.saving === "manual" ? qsTr("Nothing is kept by itself. Save one below, or from System > Sessions in the menu.")
                : page.saving === "off" ? qsTr("What is open is forgotten when you log out. Sessions you saved yourself stay.") : ""
        ChoiceRow {
            label: qsTr("Save my session")
            sublabel: qsTr("Which apps are open, and where")
            keywords: qsTr("automatic manual off disable privacy keep remember")
            setting: "startup.saving"
            options: [
                { value: "automatic", text: qsTr("Automatically") },
                { value: "manual", text: qsTr("Only when I save it") },
                { value: "off", text: qsTr("Off") },
            ]
        }
        ChoiceRow {
            visible: page.saving !== "off"
            label: qsTr("Open it when I log in")
            sublabel: backend.values["startup.session"] === "offer" ? qsTr("Starts empty, with a notification to open everything from")
                      : qsTr("The same apps, on their workspaces, in their places")
            keywords: qsTr("restore reopen windows continue where you left off")
            setting: "startup.session"
            options: [
                { value: "always", text: qsTr("Always") },
                { value: "ask", text: qsTr("Ask me first") },
                { value: "offer", text: qsTr("Offer it later") },
                { value: "never", text: qsTr("Never") },
            ]
        }
        SettingRow {
            visible: page.saved.length > 0 && page.opens
            label: qsTr("Which session")
            keywords: qsTr("saved same every time")
            ChoiceBox {
                maxWidth: Math.round(240 * ui.scale)
                model: page.logins
                textRole: "text"
                valueRole: "name"
                currentIndex: Math.max(0, page.logins.findIndex(l => l.name !== "" && page.saved.some(s => s.name === l.name && s.login)))
                onActivated: backend.act("session.pick", [currentValue], ["sessions"])
                Accessible.name: qsTr("Session to open at login")
            }
        }
        ToggleRow {
            visible: page.opens
            setting: "startup.fresh"
            label: qsTr("Start fresh next time")
            sublabel: qsTr("Opens nothing at the next login, that one time only")
        }
    }

    SettingsGroup {
        title: qsTr("Commands")
        footer: page.commands === "daredevil" ? qsTr("Every command runs again, the dangerous ones too. Only what ends the session, such as a reboot, doesn't. Choose less to erase the ones that were kept.")
                : page.replays ? qsTr("Each command runs again with everything it was told. Turn this off to erase the ones that were kept.")
                : qsTr("Only apps, and terminal programs that just show something, come back.")
        ChoiceRow {
            label: qsTr("Run commands again")
            sublabel: qsTr("What is still running in a terminal starts over. Risky for some commands.")
            keywords: qsTr("terminal replay repeat danger daredevil server script")
            setting: "startup.commands"
            options: [
                { value: "off", text: qsTr("Never") },
                { value: "on", text: qsTr("The safer ones") },
                { value: "daredevil", text: qsTr("Daredevil") },
            ]
            // More danger is asked about first, less never is.
            choose: value => {
                if (value === "daredevil" && page.commands !== value) daring.open()
                else if (value === "on" && !page.replays) replaying.open()
                else backend.set("startup.commands", value)
            }
        }
    }

    SettingsGroup {
        title: qsTr("Always open at login")
        footer: qsTr("These open every time, whether they were open last time or not.")
        Repeater {
            model: page.items
            delegate: SettingRow {
                required property var modelData
                label: modelData.name || modelData.command
                sublabel: modelData.name && modelData.name !== modelData.command && !modelData.iconFile ? modelData.command : ""
                iconSource: page.file(modelData.iconFile)
                glyph: iconSource.length > 0 ? "" : "\u{F0463}"
                Remove { onClicked: backend.act("autostart.remove", [modelData.command], ["loginItems"]) }
            }
        }
        SettingRow {
            label: qsTr("An app")
            ChoiceBox {
                id: app
                maxWidth: Math.round(240 * ui.scale)
                model: backend.lists.apps || []
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose an app")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("App to open at login")
            }
            DenButton {
                text: qsTr("Add")
                enabled: app.currentIndex >= 0
                // uwsm starts an app from its desktop entry by id.
                onClicked: { backend.act("autostart.add", [app.currentValue + ".desktop", app.currentText], ["loginItems"]); app.currentIndex = -1 }
            }
        }
        SettingRow {
            label: qsTr("A command")
            DenField { id: command; width: Math.round(240 * ui.scale); placeholderText: qsTr("e.g. syncthing") }
            DenButton {
                text: qsTr("Add")
                enabled: command.text.trim().length > 0
                onClicked: { backend.act("autostart.add", [command.text.trim(), ""], ["loginItems"]); command.text = "" }
            }
        }
    }

    SettingsGroup {
        visible: page.fromFile.length > 0
        title: qsTr("From autostart.lua")
        footer: qsTr("These are in your own ~/.config/hypr/autostart.lua; edit that file to change them.")
        Repeater {
            model: page.fromFile
            delegate: SettingRow { required property string modelData; label: modelData; dimmed: true }
        }
    }

    SettingsGroup {
        title: qsTr("Apps with their own rule")
        footer: qsTr("Every other app reopens, and the desktop waits for it.")
        Repeater {
            model: page.ruled
            delegate: SettingRow {
                id: rule
                required property var modelData
                label: modelData.name
                iconSource: page.file(modelData.iconFile)
                ChoiceBox {
                    model: page.rules
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: page.rules.findIndex(r => r.value === rule.modelData.how)
                    onActivated: backend.act("session.rule", [rule.modelData.id, currentValue], ["sessions"])
                    Accessible.name: rule.label
                }
                Remove { onClicked: backend.act("session.rule", [rule.modelData.id, "open"], ["sessions"]) }
            }
        }
        SettingRow {
            label: qsTr("Another app")
            ChoiceBox {
                id: ruleApp
                maxWidth: Math.round(240 * ui.scale)
                model: (backend.lists.apps || []).filter(a => !page.ruled.some(r => r.id === a.id))
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose an app")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("App to make a rule for")
            }
            DenButton {
                text: qsTr("Add")
                enabled: ruleApp.currentIndex >= 0
                onClicked: { backend.act("session.rule", [ruleApp.currentValue, "never"], ["sessions"]); ruleApp.currentIndex = -1 }
            }
        }
    }

    SettingsGroup {
        visible: page.unknown.length > 0
        title: qsTr("Reopen these too")
        footer: page.replays ? qsTr("Reynard doesn't know these. Turn off the ones that shouldn't run again.")
                             : qsTr("Reynard doesn't know these, so they stay closed unless you turn them on. Only the program opens, never the command you typed.")
        Repeater {
            model: page.unknown
            delegate: SettingRow {
                id: other
                required property var modelData
                label: modelData.name
                sublabel: modelData.kind === "program" ? qsTr("In a terminal") : qsTr("App without a launcher")
                iconSource: page.file(modelData.iconFile)
                glyph: iconSource.length > 0 ? "" : modelData.kind === "program" ? "\u{F018D}" : "\u{F0614}"
                DenToggle {
                    checked: other.modelData.how !== "never"
                    onToggled: backend.act("session.rule", [other.modelData.id, checked ? "never" : "open"], ["sessions"])
                    Accessible.name: other.label
                }
            }
        }
    }

    SettingsGroup {
        visible: page.stuck.length > 0
        title: qsTr("Can't be reopened")
        footer: qsTr("These are open now, but have no launcher to start them from again.")
        Repeater {
            model: page.stuck
            delegate: SettingRow { required property var modelData; label: modelData.name; iconSource: page.file(modelData.iconFile); dimmed: true }
        }
    }

    SettingsGroup {
        title: qsTr("Saved sessions")
        Repeater {
            model: page.saved
            delegate: SettingRow {
                required property var modelData
                label: modelData.name
                sublabel: (modelData.only ? qsTr("One workspace, opens on an empty one") : page.size(modelData)) + "\n" + page.names(modelData)
                DenButton {
                    visible: !modelData.only
                    glyph: "\u{F04E6}"
                    bordered: false
                    highlighted: modelData.follows
                    tooltip: modelData.follows ? qsTr("Keeps up with what you change while it is open") : qsTr("Stays as you saved it")
                    onClicked: backend.act("session.follow", [modelData.name, !modelData.follows], ["sessions"])
                }
                DenButton { text: qsTr("Open"); tooltip: qsTr("Beside what is open now"); onClicked: backend.act("session.open", [modelData.name]) }
                DenButton { visible: !modelData.only; text: qsTr("Switch"); tooltip: qsTr("Closes what is open now first"); onClicked: backend.act("session.switch", [modelData.name]) }
                Remove { onClicked: { removing.name = modelData.name; removing.open() } }
            }
        }
        SettingRow {
            label: qsTr("What is open now")
            DenField { id: sessionName; width: Math.round(240 * ui.scale); placeholderText: qsTr("e.g. Work"); onAccepted: save.clicked() }
            DenButton {
                id: save
                text: page.saved.some(s => s.name === sessionName.text.trim()) ? qsTr("Replace") : qsTr("Save")
                enabled: sessionName.text.trim().length > 0
                onClicked: if (enabled) { backend.act("session.save", [sessionName.text.trim()], ["sessions"]); sessionName.text = "" }
            }
        }
    }

    SettingsGroup {
        visible: page.earlier.length > 0
        title: qsTr("Earlier sessions")
        footer: qsTr("The last few are kept, on this computer only.")
        Repeater {
            model: page.earlier
            delegate: SettingRow {
                required property var modelData
                label: page.when(modelData)
                sublabel: page.size(modelData) + "\n" + page.names(modelData)
                DenButton { text: qsTr("Open"); onClicked: backend.act("session.openEarlier", [modelData.name]) }
            }
        }
        ButtonRow {
            label: qsTr("All of them")
            text: qsTr("Forget")
            onClicked: backend.act("session.forget", [], ["sessions"])
        }
    }

    component Said: Text {
        Layout.fillWidth: true
        color: ui.muted
        font.family: ui.font
        font.pixelSize: ui.small
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }

    component Danger: ColumnLayout {
        required property var modelData
        Layout.fillWidth: true
        spacing: ui.s(1)
        Said { text: modelData.does; color: ui.urgent; font.pixelSize: ui.body }
        Said { text: modelData.then }
    }

    DenDialog {
        id: daring
        title: qsTr("Feeling like a daredevil?")
        acceptText: qsTr("I'm a daredevil")
        rejectText: qsTr("Maybe not")
        onAccepted: backend.set("startup.commands", "daredevil")
        Said { text: qsTr("Nothing dangerous is left out any more. Whatever is still running when you leave runs again when you log in, without asking:") }
        Repeater { model: page.dares; delegate: Danger {} }
        Said { text: qsTr("What runs as root asks for your password again, unless you set it up not to. Commands with a password in them are kept with it, in a file only you can read.") }
        Said { text: qsTr("Only what ends the session, such as a reboot, is still left out. What they do can't be undone.") }
    }

    DenDialog {
        id: replaying
        title: qsTr("Run commands again?")
        acceptText: qsTr("Turn on")
        onAccepted: backend.set("startup.commands", "on")
        Said { text: qsTr("A server or a log viewer comes back just as you left it. But some commands do harm the second time:") }
        Repeater { model: page.dangers; delegate: Danger {} }
        Said { text: qsTr("Reynard leaves out anything run as root, commands known to delete, and any that look like they have a password in them. It can't know what a script does.") }
        Said { text: qsTr("Your commands are kept in a file only you can read. Turning this off erases them.") }
    }

    DenDialog {
        id: removing
        property string name
        title: qsTr("Remove %1?").arg(name)
        acceptText: qsTr("Remove")
        onAccepted: backend.act("session.remove", [name], ["sessions"])
        Text {
            Layout.fillWidth: true
            text: qsTr("The apps in it stay as they are.")
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
