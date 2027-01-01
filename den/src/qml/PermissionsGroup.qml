import QtQuick

// What one person may do without being an administrator, or, without a name,
// what everybody like that may unless their own page says otherwise. polkit
// enforces it; `reynard user` keeps the list and asks for an administrator.
SettingsGroup {
    id: group
    property string user
    property string name
    readonly property bool everybody: user.length === 0
    readonly property var permissions: backend.lists.permissions || ({})
    readonly property var defaults: permissions.default || ({})
    readonly property var own: everybody ? defaults : ((permissions.users || {})[user] || {})
    readonly property bool working: backend.busy.indexOf("users.permit") >= 0

    component PermissionRow: SettingRow {
        id: row
        property string permission
        // A program opens the TPM by itself, so there is nobody to ask.
        property bool asks: true
        readonly property string standard: asks ? "ask" : "deny"
        readonly property string normal: group.everybody ? standard : group.defaults[permission] || standard
        readonly property string chosen: group.own[permission] || (group.everybody ? standard : "")
        readonly property var words: ({ allow: qsTr("Allowed"), ask: qsTr("Ask an administrator"), deny: qsTr("Not allowed") })
        readonly property var choices: {
            const list = [{ value: "allow", text: words.allow }]
            if (asks) list.push({ value: "ask", text: words.ask })
            list.push({ value: "deny", text: words.deny })
            if (!group.everybody) list.unshift({ value: "", text: qsTr("Default: %1").arg(words[normal]) })
            return list
        }

        ChoiceBox {
            enabled: !group.working
            maxWidth: ui.s(290)
            model: row.choices
            textRole: "text"
            valueRole: "value"
            currentIndex: row.choices.findIndex(c => c.value === row.chosen)
            onActivated: {
                const value = currentValue === "" || (group.everybody && currentValue === row.standard) ? "reset" : currentValue
                if (currentValue !== row.chosen)
                    backend.act("users.permit", [group.user, row.permission, value], ["permissions"])
                // What was chosen shows once an administrator has agreed to it.
                currentIndex = Qt.binding(() => row.choices.findIndex(c => c.value === row.chosen))
            }
            Accessible.name: row.label
        }
    }

    title: qsTr("Permissions")
    keywords: qsTr("parental control rights account allow restrict")

    PermissionRow {
        permission: "update"
        label: qsTr("Update the system")
        glyph: "\u{F06B0}"
    }
    PermissionRow {
        permission: "firmware"
        label: qsTr("Update firmware")
        glyph: "\u{F061A}"
    }
    PermissionRow {
        permission: "power"
        label: qsTr("Shut down while others are signed in")
        sublabel: qsTr("Or restart. The others lose what they have open")
        glyph: "\u{F0425}"
    }
    PermissionRow {
        permission: "apps"
        label: qsTr("Install apps for everyone")
        sublabel: qsTr("And remove them. Anybody can install apps for themselves")
        glyph: "\u{F003B}"
    }
    PermissionRow {
        permission: "system"
        label: qsTr("Change the computer's settings")
        sublabel: qsTr("Hostname, time zone, region and DNS")
        glyph: "\u{F0493}"
    }
    PermissionRow {
        permission: "devices"
        label: qsTr("Manage devices and networks")
        sublabel: qsTr("Printers, the firewall, and Wi-Fi for everyone")
        glyph: "\u{F042A}"
    }
    PermissionRow {
        permission: "edition"
        label: qsTr("Switch the edition")
        glyph: "\u{F04E1}"
    }
    PermissionRow {
        visible: group.permissions.hasTpm === true
        permission: "tpm"
        asks: false
        label: qsTr("Use the TPM for an SSH key")
        sublabel: qsTr("Whoever can use this chip can also erase it, with the key that unlocks the drive")
        glyph: "\u{F0306}"
    }
}
