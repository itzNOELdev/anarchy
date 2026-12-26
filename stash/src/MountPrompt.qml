import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore

// GVfs's password request while connecting to another machine whose keys
// aren't set up, or its question about a server it can't vouch for (a key
// seen for the first time, a certificate that can't be verified), put to
// the user in the window. The wording comes from GVfs, already translated.
StashDialog {
    id: prompt

    readonly property var mounter: backend.mounter
    // What is asked, kept while the prompt fades out: the mounter forgets it
    // as soon as it's answered.
    property var asked: ({ prompt: "", choices: [], needsDomain: false, canRemember: false, guestAllowed: false })
    readonly property bool question: asked.choices.length > 0
    function take() {
        if (mounter.asking)
            asked = { prompt: mounter.prompt, choices: mounter.choices, needsDomain: mounter.needsDomain,
                      canRemember: mounter.canRemember, guestAllowed: mounter.guestAllowed }
    }
    Connections {
        target: prompt.mounter
        function onAskingChanged() { prompt.take() }
    }
    property bool remember: false

    Settings {
        category: "connect"
        property alias rememberPassword: prompt.remember
    }

    title: question ? qsTr("Check the server") : qsTr("Sign in")
    cardWidth: 600
    spacing: 18
    up: mounter.asking

    // Each request starts fresh, whichever way the last one closed
    // (Connect, Cancel, Escape or GVfs giving up), so a password typed for
    // one machine is never offered to the next, nor kept once it's closed.
    // A question takes the keyboard with none of its answers picked, so Tab
    // goes to them and nothing is answered by a stray Enter.
    function reset() {
        take()
        password.text = ""
        if (up && question) {
            forceActiveFocus()
        } else if (up) {
            user.text = mounter.user
            domain.text = mounter.domain
            rememberBox.checked = prompt.remember
            password.forceActiveFocus()
        }
    }

    onToggled: reset()

    function submit() {
        if (prompt.mounter.canRemember)
            prompt.remember = rememberBox.checked
        prompt.mounter.providePassword(user.text, password.text, domain.text, rememberBox.checked)
    }

    // A click outside the card does nothing: GVfs waits for an answer,
    // which only the buttons or Escape give.
    Shortcut { sequence: "Escape"; enabled: prompt.up; context: Qt.WindowShortcut; onActivated: prompt.mounter.cancel() }

    // Aligned explicitly, so that it's mirrored: GVfs may word it in
    // another language than Stash's.
    StashText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        text: prompt.asked.prompt
        color: theme.foreground
        wrapMode: Text.Wrap
    }

    PlainField {
        id: user
        visible: !prompt.question
        Layout.fillWidth: true
        placeholderText: qsTr("User")
    }
    PlainField {
        id: domain
        visible: !prompt.question && prompt.asked.needsDomain
        Layout.fillWidth: true
        placeholderText: qsTr("Domain or workgroup")
        onAccepted: password.forceActiveFocus()
    }
    PlainField {
        id: password
        visible: !prompt.question
        Layout.fillWidth: true
        placeholderText: qsTr("Password")
        echoMode: TextInput.Password
        onAccepted: prompt.submit()
    }

    StashCheckBox {
        id: rememberBox
        visible: !prompt.question && prompt.asked.canRemember
        Layout.fillWidth: true
        text: qsTr("Remember the password in the keyring")
    }

    actions: [
        // A question's own answers, none of them the default: going ahead
        // with a server that couldn't be checked takes a deliberate click.
        Repeater {
            model: prompt.asked.choices
            PlainButton {
                required property string modelData
                required property int index
                width: Math.min(implicitWidth, prompt.actionsWidth)
                text: modelData
                onClicked: prompt.mounter.choose(index)
            }
        },
        PlainButton {
            visible: !prompt.question
            width: Math.min(implicitWidth, prompt.actionsWidth)
            text: qsTr("Cancel")
            onClicked: prompt.mounter.cancel()
        },
        PlainButton {
            visible: !prompt.question && prompt.asked.guestAllowed
            width: Math.min(implicitWidth, prompt.actionsWidth)
            text: qsTr("Connect as Guest")
            onClicked: prompt.mounter.connectAsGuest()
        },
        PlainButton {
            visible: !prompt.question
            width: Math.min(implicitWidth, prompt.actionsWidth)
            text: qsTr("Connect")
            primary: true
            onClicked: prompt.submit()
        }
    ]
}
