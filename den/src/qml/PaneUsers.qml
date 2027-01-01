import QtQuick
import QtQuick.Layouts

// Everyone with an account on this computer. `reynard user` does the work, and
// an administrator's password is asked for before anything but one's own name.
SettingsPage {
    id: page
    pane: "users"
    title: qsTr("Users")
    tagline: page.people.length > 0 ? qsTr("%n accounts", "", page.people.length) : ""
    glyph: "\u{F000E}"
    description: qsTr("Give everyone their own files, apps' settings and look, behind their own password.")
    lists: ["users"]

    readonly property var people: backend.lists.users || []
    readonly property bool working: ["users.add", "users.remove", "users.admin", "users.password", "users.name"].some(a => backend.busy.indexOf(a) >= 0)

    SettingsGroup {
        title: qsTr("Who Uses This Computer")
        footer: page.people.length > 1 ? qsTr("Switch User, in the System menu and on the lock screen, lets somebody else sign in while your apps stay open.")
                                       : qsTr("With a second account, Switch User appears in the System menu and on the lock screen.")
        Repeater {
            model: page.people
            delegate: NavRow {
                id: person
                required property var modelData
                implicitHeight: naturalHeight + ui.s(4)
                label: modelData.name
                sublabel: [modelData.you ? qsTr("You") : "",
                           modelData.admin ? qsTr("Administrator") : qsTr("Standard"),
                           modelData.signedIn && !modelData.you ? qsTr("Signed in") : ""].filter(s => !!s).join(" · ")
                onOpen: win.openSub("UsersPerson", modelData.name, { user: modelData.user })
                leading: Component { PersonPicture { picture: person.modelData.picture; name: person.modelData.name } }
            }
        }
        NavRow {
            label: qsTr("Standard Accounts")
            sublabel: qsTr("What everybody who isn't an administrator may do")
            glyph: "\u{F0849}"
            onOpen: win.openSub("UsersStandard", qsTr("Standard Accounts"))
        }
        ButtonRow {
            label: qsTr("Add somebody")
            keywords: qsTr("new user account create family guest child")
            sublabel: qsTr("Asks for an administrator's password")
            glyph: "\u{F0014}"
            busy: page.working
            text: qsTr("Add")
            onClicked: add.open()
        }
    }

    DenDialog {
        id: add
        property bool admin: false
        // Follows the name until it is typed itself.
        property bool ownUsername: false
        readonly property string wrong: {
            if (username.text.length > 0 && !/^[a-z_][a-z0-9_-]{0,31}$/.test(username.text))
                return qsTr("A username is lowercase letters, numbers, - and _, and starts with a letter.")
            if (page.people.some(p => p.user === username.text)) return qsTr("That username is taken.")
            if (/[:,=]/.test(fullName.text)) return qsTr("A name can't have a colon, comma or equals sign in it.")
            if (again.text.length > 0 && again.text !== password.text) return qsTr("The two passwords are not the same.")
            return ""
        }
        title: qsTr("Add Somebody")
        acceptText: qsTr("Add")
        canAccept: wrong.length === 0 && username.text.length > 0 && password.text.length > 0 && again.text === password.text
        onAboutToShow: {
            for (const field of [fullName, username, password, again]) field.text = ""
            admin = false
            ownUsername = false
            Qt.callLater(function() { fullName.forceActiveFocus() })
        }
        onAccepted: {
            backend.act("users.add", [username.text, fullName.text.trim(), password.text, admin], ["users"])
            password.text = ""
            again.text = ""
        }
        DenField {
            id: fullName
            Layout.fillWidth: true
            maximumLength: 60
            placeholderText: qsTr("Name")
            onTextEdited: if (!add.ownUsername)
                username.text = text.normalize("NFD").toLowerCase().trim().split(/\s+/)[0].replace(/[^a-z0-9_-]/g, "").replace(/^[^a-z_]+/, "")
        }
        DenField {
            id: username
            Layout.fillWidth: true
            maximumLength: 32
            placeholderText: qsTr("Username")
            onTextEdited: add.ownUsername = text.length > 0
        }
        DenField {
            id: password
            Layout.fillWidth: true
            placeholderText: qsTr("Password")
            echoMode: TextInput.Password
        }
        DenField {
            id: again
            Layout.fillWidth: true
            placeholderText: qsTr("The same password again")
            echoMode: TextInput.Password
            onAccepted: add.accept()
        }
        SettingRow {
            id: makeAdmin
            Layout.fillWidth: true
            label: qsTr("Administrator")
            sublabel: qsTr("May change the system, install apps for everyone, and manage these accounts")
            clickable: true
            onActivated: add.admin = !add.admin
            DenToggle {
                checked: add.admin
                onToggled: makeAdmin.activated()
                Accessible.role: Accessible.CheckBox
                Accessible.name: makeAdmin.label
                Accessible.checked: checked
            }
        }
        Text {
            Layout.fillWidth: true
            visible: add.wrong.length > 0
            text: add.wrong
            horizontalAlignment: Text.AlignLeft
            color: ui.urgent
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
