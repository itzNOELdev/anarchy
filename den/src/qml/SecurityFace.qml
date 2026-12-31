import QtQuick
import QtQuick.Layouts

// Face Unlock: the looks it knows, what a face may open, and Poker Face, which
// lets an ordinary webcam open more than the lock screen. The helper behind
// `reynard security face` keeps all of it, and asks for the password before
// anything new may be opened.
SettingsPage {
    id: page
    pane: ""
    lists: ["face"]
    // Setup happens on its own screen; check back for when it is done.
    pollMs: 5000

    readonly property var face: backend.lists.face || ({})
    readonly property var looks: face.looks || []
    readonly property bool ready: looks.length > 0
    readonly property var camera: (ready ? face.camera : face.best) || null
    readonly property bool infrared: !!camera && camera.infrared === true
    readonly property bool risky: infrared || face.poker === true
    readonly property bool working: ["face.switch", "face.poker", "face.forget"].some(a => backend.busy.indexOf(a) >= 0)

    function change(action, args) { backend.act(action, args, ["face", "security"]) }

    component Words: Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        color: ui.muted
        font.family: ui.font
        font.pixelSize: ui.small
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }

    // One thing a face may open. On asks for the password, off doesn't.
    component UseRow: SettingRow {
        id: use
        property string what
        property bool needsPoker: true
        readonly property bool on: page.face[what] === true
        readonly property bool allowed: on || !needsPoker || page.risky
        dimmed: !allowed
        clickable: allowed && !page.working
        busy: page.working
        onActivated: {
            if (!allowed || page.working) return
            if (on) page.change("face.switch", [what, false, ""])
            else { confirm.what = what; confirm.label = label; confirm.open() }
        }
        DenToggle {
            checked: use.on
            enabled: use.allowed && !page.working
            onToggled: use.activated()
            Accessible.role: Accessible.CheckBox
            Accessible.name: use.label
            Accessible.checked: checked
        }
    }

    SettingsGroup {
        visible: !page.ready
        title: page.camera ? page.camera.name : qsTr("No camera")
        footer: page.infrared ? qsTr("Your camera sees in infrared, so it also works in the dark. This is new, and still being tested.")
                              : qsTr("No picture is ever kept, only numbers that describe your face, and they stay on this computer. Your password keeps working everywhere.")
        ButtonRow {
            label: qsTr("Your face")
            sublabel: qsTr("Look at the screen instead of typing your password")
            glyph: "\u{F205D}"
            glyphFamily: "reynard"
            dimmed: !page.camera
            text: qsTr("Set Up")
            onClicked: if (page.camera) backend.act("face.setup", [], ["face"])
        }
    }

    SettingsGroup {
        visible: page.ready
        title: page.camera ? page.camera.name : ""
        footer: page.face.password_due ? qsTr("Your password hasn\u2019t been typed for a week. Type it on the lock screen once, and your face works again.")
              : page.face.locked_for > 0 ? qsTr("Too many tries. Your face works again once you type your password on the lock screen, or in a few minutes.")
              : qsTr("No picture is kept, only numbers that describe your face, and they stay on this computer.")
        Repeater {
            model: page.looks
            delegate: SettingRow {
                id: look
                required property string modelData
                label: modelData
                glyph: "\u{F205D}"
                glyphFamily: "reynard"
                DenButton {
                    text: qsTr("Remove")
                    enabled: !page.working
                    onClicked: {
                        if (page.looks.length === 1) forgetAll.open()
                        else page.change("face.forget", [look.modelData])
                    }
                }
            }
        }
        ButtonRow {
            visible: page.looks.length < 3
            label: qsTr("Another look")
            sublabel: qsTr("With glasses, or a beard")
            glyph: "\u{F0415}"
            text: qsTr("Add")
            onClicked: backend.act("face.add", [], ["face"])
        }
        ButtonRow {
            label: qsTr("See if it knows you")
            sublabel: qsTr("Looks once, and opens nothing")
            glyph: "\u{F0208}"
            text: qsTr("Try It")
            onClicked: backend.act("face.try", [])
        }
    }

    SettingsGroup {
        visible: page.ready
        title: qsTr("Use It For")
        footer: qsTr("Nothing is approved by just sitting there: apart from on the lock screen, the camera looks only after you press Enter or click the eyes. After logging in with your face, saved passwords stay locked until an app asks for your password once.")
        UseRow {
            label: qsTr("The lock screen")
            what: "lock"
            needsPoker: false
            glyph: "\u{F033E}"
        }
        UseRow {
            label: qsTr("Approving things")
            keywords: qsTr("prompt polkit administrator")
            sublabel: allowed ? "" : qsTr("Needs Poker Face")
            what: "prompt"
            glyph: "\u{F0565}"
        }
        UseRow {
            label: qsTr("sudo in terminals")
            sublabel: allowed ? "" : qsTr("Needs Poker Face")
            what: "sudo"
            glyph: "\u{F018D}"
        }
        UseRow {
            label: qsTr("Logging in after a restart")
            sublabel: allowed ? "" : qsTr("Needs Poker Face")
            what: "login"
            glyph: "\u{F0342}"
        }
    }

    SettingsGroup {
        visible: page.ready && !page.infrared
        title: qsTr("At Your Own Risk")
        SettingRow {
            id: poker
            label: qsTr("Poker Face")
            sublabel: qsTr("Let this ordinary webcam open more than the lock screen")
            glyph: "\u{F18AE}"
            clickable: !page.working
            busy: page.working
            onActivated: {
                if (page.working) return
                if (page.face.poker) page.change("face.poker", [false, ""])
                else pokerFace.open()
            }
            DenToggle {
                checked: page.face.poker === true
                enabled: !page.working
                onToggled: poker.activated()
                Accessible.role: Accessible.CheckBox
                Accessible.name: poker.label
                Accessible.checked: checked
            }
        }
    }

    SettingsGroup {
        visible: page.ready
        ButtonRow {
            label: qsTr("Stop using Face Unlock")
            sublabel: qsTr("Forgets your face and asks for your password everywhere")
            glyph: "\u{F01B4}"
            text: qsTr("Remove")
            onClicked: forgetAll.open()
        }
    }

    DenDialog {
        id: confirm
        property string what
        property string label
        title: label
        acceptText: qsTr("Turn On")
        canAccept: password.text.length > 0
        onAboutToShow: { password.text = ""; Qt.callLater(function() { password.forceActiveFocus() }) }
        onAccepted: { page.change("face.switch", [what, true, password.text]); password.text = "" }
        Words {
            text: confirm.what === "login" ? qsTr("Whoever looks like you could then log in to this computer. Saved passwords stay locked until your password is typed once.")
                : confirm.what === "lock" ? qsTr("Your password makes sure it is you.")
                : qsTr("A program that runs as you could ask for this while you sit at the screen. Your password makes sure it is you who turns it on.")
        }
        DenField {
            id: password
            Layout.fillWidth: true
            placeholderText: qsTr("Your password")
            echoMode: TextInput.Password
            onAccepted: confirm.accept()
        }
    }

    DenDialog {
        id: pokerFace
        title: qsTr("Turn on Poker Face?")
        acceptText: qsTr("Turn It On")
        rejectText: qsTr("Keep It Off")
        canAccept: pokerPassword.text.length > 0
        onAboutToShow: { pokerPassword.text = ""; Qt.callLater(function() { pokerPassword.forceActiveFocus() }) }
        onAccepted: { page.change("face.poker", [true, pokerPassword.text]); pokerPassword.text = "" }
        Words { text: qsTr("An ordinary webcam sees only a picture. A good photo, video or mask of you can fool it, and so can somebody who looks a lot like you.") }
        Words { text: qsTr("With Poker Face you may let it approve changes to the system, run sudo and log you in. A program that runs as you could also ask for those while you sit at the screen.") }
        Words { text: qsTr("Turning it on opens nothing yet: you choose each one. Your password keeps working everywhere.") }
        DenField {
            id: pokerPassword
            Layout.fillWidth: true
            placeholderText: qsTr("Your password")
            echoMode: TextInput.Password
            onAccepted: pokerFace.accept()
        }
    }

    DenDialog {
        id: forgetAll
        title: qsTr("Forget your face?")
        acceptText: qsTr("Forget It")
        onAccepted: page.change("face.forget", [""])
        Words { text: qsTr("Everything Face Unlock knows about you is deleted, and your password is asked for everywhere. You can set it up again at any time.") }
    }
}
