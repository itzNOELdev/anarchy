import QtQuick
import QtQuick.Layouts

// One account: its name, whether it is an administrator's, its password, and
// deleting it.
SettingsPage {
    id: page
    pane: ""
    lists: ["users", "permissions"]

    readonly property var people: backend.lists.users || []
    // Kept here, as another page's parameters replace the window's.
    property string user
    Component.onCompleted: user = (win.subParams || {}).user || ""
    readonly property var person: people.find(p => p.user === user) || ({ user: user, name: "", picture: "", admin: false, signedIn: false, you: false })
    readonly property bool working: ["users.remove", "users.admin", "users.password", "users.name"].some(a => backend.busy.indexOf(a) >= 0)
    // Somebody has to be able to change the system.
    readonly property bool onlyAdmin: person.admin && people.filter(p => p.admin).length === 1
    // Back to the list once the account is gone.
    onPeopleChanged: if (user.length > 0 && people.length > 0 && !people.some(p => p.user === user)) win.back()

    component Words: Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        color: ui.muted
        font.family: ui.font
        font.pixelSize: ui.small
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }

    SettingsGroup {
        SettingRow {
            label: qsTr("Name")
            sublabel: page.person.user
            busy: backend.busy.indexOf("users.name") >= 0
            leading: Component { PersonPicture { picture: page.person.picture; name: page.person.name } }
            DenField {
                width: ui.s(220)
                maximumLength: 60
                text: page.person.name
                onAccepted: if (text.trim().length > 0 && text.trim() !== page.person.name) backend.act("users.name", [page.user, text.trim()], ["users"])
                onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => page.person.name)
                Accessible.name: qsTr("Name")
            }
        }
        ButtonRow {
            visible: page.person.you
            label: qsTr("Your picture")
            glyph: "\u{F0004}"
            text: qsTr("Change")
            onClicked: { win.go("lock"); win.show(qsTr("Picture")) }
        }
        SettingRow {
            id: admin
            readonly property bool fixed: page.onlyAdmin || page.working
            label: qsTr("Administrator")
            sublabel: page.onlyAdmin ? qsTr("The only one, so this stays on")
                                     : qsTr("May change the system, install apps for everyone, and manage these accounts")
            glyph: "\u{F0498}"
            tint: page.person.admin ? ui.accent : ui.fg
            busy: backend.busy.indexOf("users.admin") >= 0
            clickable: !fixed
            onActivated: if (!fixed) backend.act("users.admin", [page.user, !page.person.admin], ["users"])
            DenToggle {
                checked: page.person.admin
                interactive: !admin.fixed
                onToggled: admin.activated()
                Accessible.role: Accessible.CheckBox
                Accessible.name: admin.label
                Accessible.checked: checked
            }
        }
        ButtonRow {
            label: qsTr("Password")
            sublabel: page.person.you ? "" : qsTr("For somebody who forgot theirs")
            glyph: "\u{F0306}"
            busy: backend.busy.indexOf("users.password") >= 0
            text: qsTr("Change")
            onClicked: page.person.you ? backend.act("launch", ["password"]) : renew.open()
        }
    }

    PermissionsGroup {
        visible: page.person.name.length > 0 && !page.person.admin
        user: page.user
    }

    SettingsGroup {
        visible: !page.person.you
        ButtonRow {
            label: qsTr("Delete this account")
            sublabel: page.person.signedIn ? qsTr("They have to log out first")
                    : page.onlyAdmin ? qsTr("The only administrator can't be deleted") : ""
            glyph: "\u{F01B4}"
            dimmed: page.person.signedIn || page.onlyAdmin
            busy: backend.busy.indexOf("users.remove") >= 0
            text: qsTr("Delete")
            onClicked: if (!dimmed) remove.open()
        }
    }

    DenDialog {
        id: renew
        title: qsTr("New password for %1").arg(page.person.name)
        acceptText: qsTr("Change")
        canAccept: password.text.length > 0 && password.text === again.text
        onAboutToShow: { password.text = ""; again.text = ""; Qt.callLater(function() { password.forceActiveFocus() }) }
        onAccepted: {
            backend.act("users.password", [page.user, password.text], ["users"])
            password.text = ""
            again.text = ""
        }
        Words { text: qsTr("Passwords their apps and browsers saved stay locked with the old one, until they remember it.") }
        DenField {
            id: password
            Layout.fillWidth: true
            placeholderText: qsTr("New password")
            echoMode: TextInput.Password
        }
        DenField {
            id: again
            Layout.fillWidth: true
            placeholderText: qsTr("The same password again")
            echoMode: TextInput.Password
            onAccepted: renew.accept()
        }
    }

    DenDialog {
        id: remove
        property bool keep: true
        title: qsTr("Delete %1's account?").arg(page.person.name)
        acceptText: qsTr("Delete")
        onAboutToShow: keep = true
        onAccepted: backend.act("users.remove", [page.user, keep], ["users"])
        SettingRow {
            id: keepFiles
            Layout.fillWidth: true
            label: qsTr("Keep their files")
            sublabel: remove.keep ? qsTr("In the home folder's %1.deleted, which only administrators can open").arg(page.person.user)
                                  : qsTr("Everything they have on this computer is deleted for good")
            clickable: true
            onActivated: remove.keep = !remove.keep
            DenToggle {
                checked: remove.keep
                onToggled: keepFiles.activated()
                Accessible.role: Accessible.CheckBox
                Accessible.name: keepFiles.label
                Accessible.checked: checked
            }
        }
    }
}
