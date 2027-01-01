import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

SettingsPage {
    id: page
    pane: "general"
    lists: ["about", "system", "permissions"]

    readonly property var about: backend.lists.about || ({})
    // What this person may do about the system: allow, ask or deny.
    readonly property string may: ((backend.lists.permissions || {}).mine || {}).update || "allow"
    readonly property bool system: may === "allow"
    readonly property var updates: backend.lists.updates || ({})
    readonly property bool checking: backend.busy.indexOf("list:updates") >= 0

    SettingsGroup {
        separated: false
        footer: page.system ? qsTr("Updates run in a terminal so you can follow along and answer any questions. Reynard updates the system, its apps, and itself together.")
                           : qsTr("An administrator updates the system. Here you update your own apps and tools, in a terminal where you can follow along.")
        InfoRow {
            label: qsTr("Reynard")
            value: page.about.reynard || ""
            sublabel: page.about.channel ? qsTr("%1 channel").arg(page.about.channel) : ""
        }
        ButtonRow {
            visible: page.system
            label: page.checking ? qsTr("Checking…")
                 : !page.updates.checked ? qsTr("Check whether an update is waiting")
                 : page.updates.available ? qsTr("An update is available")
                 : qsTr("Reynard is up to date")
            sublabel: page.updates.checked && page.updates.available ? (page.updates.text || "") : ""
            text: qsTr("Check Now")
            busy: page.checking
            onClicked: backend.load("updates")
        }
        ButtonRow {
            label: page.system ? qsTr("Update the system") : qsTr("Update your apps")
            text: qsTr("Update Now")
            highlighted: page.updates.available === true
            onClicked: backend.act("launch", ["update"])
        }
        ButtonRow {
            visible: page.may === "ask"
            label: qsTr("System")
            sublabel: qsTr("Asks for an administrator's password")
            text: qsTr("Update System")
            onClicked: backend.act("launch", ["imageUpdate"])
        }
    }

    SettingsGroup {
        ButtonRow {
            visible: (backend.lists.system || {}).themeExtras === true
            label: qsTr("Themes you installed")
            sublabel: qsTr("Get the latest versions from where they came from")
            text: qsTr("Update Themes")
            onClicked: backend.act("launch", ["themeUpdate"])
        }
        ButtonRow {
            visible: (backend.lists.system || {}).iconExtras === true
            label: qsTr("Icon sets you installed")
            sublabel: qsTr("Get the latest versions from where they came from")
            text: qsTr("Update Icon Sets")
            onClicked: backend.act("launch", ["iconsUpdate"])
        }
        ButtonRow {
            label: qsTr("Mise tools")
            sublabel: qsTr("Update runtimes and developer tools managed by mise")
            text: qsTr("Update Tools")
            onClicked: backend.act("launch", ["miseUpdate"])
        }
        ButtonRow {
            label: qsTr("Clock")
            keywords: qsTr("time date sync")
            sublabel: qsTr("If the time is off, sync it with the internet again")
            text: qsTr("Fix the Time")
            onClicked: backend.act("restart.clock", [])
        }
        ButtonRow {
            label: qsTr("Firmware")
            sublabel: qsTr("Updates for your computer's hardware, from fwupd")
            text: qsTr("Update Firmware")
            onClicked: backend.act("launch", ["firmware"])
        }
    }
}
