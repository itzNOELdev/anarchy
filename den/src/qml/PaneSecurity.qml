import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Passwords, ways to unlock, remote login, administrator access, git
// identity, and booting. Setup runs Reynard's own commands in a terminal,
// as its menu does, and the status of each is read back here.
SettingsPage {
    id: page
    configFiles: ["gitconfig"]
    pane: "security"
    title: qsTr("Login & Security")
    tagline: qsTr("Passwords and keys")
    glyph: "\u{F0237}"
    description: qsTr("Your password, faster ways to unlock, and keys for signing in to other machines.")
    lists: ["security", "hardware"]
    // Setup happens in a terminal; check back for when it is done.
    pollMs: 5000

    readonly property var sec: backend.lists.security || ({})
    readonly property var hw: backend.lists.hardware || ({})
    readonly property bool startupBusy: ["autologin.enable", "autologin.disable"].some(a => backend.busy.indexOf(a) >= 0)
    readonly property bool driveUnlocks: page.sec.driveUnlock === "on" || page.sec.driveUnlock === "pin"
    function toggleAutologin() {
        if (page.startupBusy) return
        if (page.sec.autologin) backend.act("autologin.disable", [], ["security"])
        else if (page.sec.driveUnlock === "on" || page.sec.driveUnlock === "unencrypted") openToAnyone.open()
        else backend.act("autologin.enable", [], ["security"])
    }
    function status(on) { return on ? qsTr("Set up") : qsTr("Not set up") }

    // A thing that is set up or not, with the command to do each.
    component SetupRow: SettingRow {
        id: srow
        property bool on: false
        property string setup
        property string remove
        sublabel: page.status(on)
        tint: on ? ui.accent : ui.fg
        DenButton {
            text: srow.on ? qsTr("Remove") : qsTr("Set Up")
            bordered: !srow.on
            visible: srow.on ? srow.remove.length > 0 : srow.setup.length > 0
            onClicked: backend.act("launch", [srow.on ? srow.remove : srow.setup], ["security"])
        }
    }

    // A thing that is on or off. The terminal it opens does the change, so the
    // switch moves once that is done.
    component SwitchRow: SettingRow {
        id: swrow
        property bool on: false
        property string setup
        property string remove
        tint: on ? ui.accent : ui.fg
        clickable: true
        onActivated: backend.act("launch", [on ? remove : setup], ["security"])
        DenToggle {
            checked: swrow.on
            onToggled: swrow.activated()
            Accessible.role: Accessible.CheckBox
            Accessible.name: swrow.label
            Accessible.checked: checked
        }
    }

    SettingsGroup {
        title: qsTr("Password")
        footer: qsTr("Your login password unlocks the screen and approves changes to the system. Each of these opens a terminal to walk you through it.")
        ButtonRow {
            label: qsTr("Login password")
            keywords: qsTr("change password")
            sublabel: qsTr("Also updates the system disk password when the drive is encrypted")
            glyph: "\u{F0306}"
            text: qsTr("Change")
            onClicked: backend.act("launch", ["password"])
        }
        ButtonRow {
            visible: page.sec.driveUnlock !== "unencrypted"
            label: qsTr("Disk encryption password")
            sublabel: qsTr("Asked for when the computer starts")
            glyph: "\u{F02CA}"
            text: qsTr("Change")
            onClicked: backend.act("launch", ["drivePassword"])
        }
    }

    SettingsGroup {
        title: qsTr("Unlocking")
        SetupRow {
            label: qsTr("Fingerprint")
            glyph: "\u{F0237}"
            on: page.sec.fingerprint === true
            setup: "fingerprint"
            remove: "fingerprintRemove"
        }
        NavRow {
            visible: caps.camera === true || page.sec.face === true
            label: qsTr("Face")
            sublabel: page.status(page.sec.face === true)
            glyph: "\u{F205D}"
            glyphFamily: "reynard"
            tint: page.sec.face ? ui.accent : ui.fg
            onOpen: win.openSub("SecurityFace", qsTr("Face"))
        }
        SetupRow {
            label: qsTr("Security key")
            keywords: qsTr("fido2 yubikey")
            glyph: "\u{F0553}"
            on: page.sec.fido2 === true
            setup: "fido2"
            remove: "fido2Remove"
        }
    }

    SettingsGroup {
        title: qsTr("Starting Up")
        footer: qsTr("Signing in automatically keeps saved passwords in a store of its own, so some apps may ask you to sign in to them again.")
        SettingRow {
            visible: ["off", "on", "pin", "unknown"].includes(page.sec.driveUnlock)
            label: qsTr("Unlock the drive automatically")
            keywords: qsTr("tpm tpm2 luks encryption pin startup")
            sublabel: page.sec.driveUnlock === "pin" ? qsTr("On: this computer's TPM unlocks it once you type your PIN")
                    : page.sec.driveUnlock === "on" ? qsTr("On: this computer's TPM unlocks it")
                    : page.sec.driveUnlock === "off" ? qsTr("Off: the drive asks for its password")
                    : qsTr("Known after the next restart")
            glyph: "\u{F02CA}"
            tint: page.driveUnlocks ? ui.accent : ui.fg
            DenButton {
                visible: page.driveUnlocks
                text: qsTr("Remove")
                bordered: false
                onClicked: backend.act("launch", ["tpmUnlockOff"], ["security"])
            }
            DenButton {
                text: page.driveUnlocks ? qsTr("Change") : qsTr("Set Up")
                onClicked: backend.act("launch", ["tpmUnlock"], ["security"])
            }
        }
        SettingRow {
            id: autologin
            label: qsTr("Log in automatically")
            keywords: qsTr("autologin automatic login passwordless startup")
            sublabel: page.sec.autologin ? qsTr("On: the computer starts to your desktop")
                                         : qsTr("Off: the login screen asks for your password")
            glyph: "\u{F05FD}"
            tint: page.sec.autologin ? ui.accent : ui.fg
            busy: page.startupBusy
            clickable: true
            onActivated: page.toggleAutologin()
            DenToggle {
                checked: page.sec.autologin === true
                interactive: !page.startupBusy
                onToggled: page.toggleAutologin()
                Accessible.role: Accessible.CheckBox
                Accessible.name: autologin.label
                Accessible.checked: checked
            }
        }
    }

    // Nothing else asks for a password on the way to the desktop then.
    DenDialog {
        id: openToAnyone
        title: qsTr("Let anyone in who turns this computer on?")
        acceptText: qsTr("Log In Automatically")
        onAccepted: backend.act("autologin.enable", [], ["security"])
        Text {
            Layout.fillWidth: true
            text: page.sec.driveUnlock === "on"
                  ? qsTr("The drive already unlocks without a password or a PIN, so nothing would be asked at all. A PIN for the drive keeps the computer closed to others.")
                  : qsTr("The drive isn't encrypted, so nothing would be asked at all.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    SettingsGroup {
        title: qsTr("Administrator")
        footer: qsTr("Both trade some safety for convenience: anything you run can then act as administrator, or reach Docker, without asking.")
        SwitchRow {
            label: qsTr("Sudo without a password")
            sublabel: page.sec.passwordlessSudo ? qsTr("On") : qsTr("Off: sudo asks for your password")
            glyph: "\u{F033E}"
            on: page.sec.passwordlessSudo === true
            setup: "sudoPasswordless"
            remove: "sudoPasswordlessOff"
        }
        SwitchRow {
            visible: page.sec.docker === true
            label: qsTr("Docker without sudo")
            // The session keeps the groups it started with, so a change shows
            // as pending until the next restart.
            sublabel: page.sec.dockerSudoless
                      ? (page.sec.dockerAfterRestart ? qsTr("On after you restart: until then docker needs sudo")
                                                     : qsTr("On: you're in the docker group"))
                      : (page.sec.dockerAfterRestart ? qsTr("Off after you restart: until then docker works without sudo")
                                                     : qsTr("Off: docker needs sudo"))
            glyph: "\u{F0868}"
            on: page.sec.dockerSudoless === true
            setup: "dockerSetup"
            remove: "dockerRemove"
        }
    }

    SettingsGroup {
        title: qsTr("Remote Login")
        footer: qsTr("The SSH server lets you sign in to this computer from another one. Turn it on only on networks you trust; a terminal walks you through it.")
        SwitchRow {
            label: qsTr("SSH server")
            sublabel: page.sec.sshd ? qsTr("On: other computers can sign in") : qsTr("Off")
            glyph: "\u{F08C0}"
            on: page.sec.sshd === true
            setup: "sshdSetup"
            remove: "sshdRemove"
        }
        ButtonRow {
            visible: page.sec.sshSyncActive === true
            label: qsTr("Sync SSH keys from GitHub")
            sublabel: qsTr("Allow SSH keys from your GitHub account to sign in here")
            glyph: "\u{F04E6}"
            text: qsTr("Sync")
            onClicked: backend.act("launch", ["sshSync"])
        }
    }

    SettingsGroup {
        visible: page.sec.sshTpmAgent === true || page.sec.tpmHardware === true || page.hw.sshAgent === true
        title: qsTr("SSH Keys")
        footer: qsTr("The key this computer signs in to other machines and GitHub with.")
        SettingRow {
            visible: page.sec.sshTpmAgent === true
            label: qsTr("SSH agent")
            sublabel: qsTr("On: using this computer's TPM SSH agent")
            glyph: "\u{F035B}"
            tint: ui.accent
        }
        SettingRow {
            visible: page.sec.sshTpmAgent !== true && page.sec.tpmHardware === true && page.hw.sshAgent === true
            label: qsTr("SSH agent")
            sublabel: qsTr("Using gcr's SSH agent; switch to TPM to hold this computer's key in hardware")
            glyph: "\u{F0306}"
            tint: ui.accent
            DenButton {
                text: qsTr("Switch to TPM")
                onClicked: backend.act("launch", ["sshSwitchTpm"], ["security", "hardware"])
            }
        }
        SetupRow {
            visible: page.sec.sshTpmAgent !== true && (page.sec.tpmHardware === true) !== (page.hw.sshAgent === true)
            label: qsTr("SSH agent")
            sublabel: page.hw.sshAgent ? qsTr("On: your SSH key passphrase is remembered for the session")
                                       : qsTr("Keep this computer's SSH key in its TPM")
            glyph: "\u{F0306}"
            on: page.hw.sshAgent === true
            setup: "sshAgent"
            remove: "sshAgentRemove"
        }
        ButtonRow {
            visible: page.sec.tpmHardware === true && page.sec.githubAuth === true
            label: qsTr("Publish SSH key to GitHub")
            sublabel: qsTr("Create this computer's TPM SSH key and add it to GitHub")
            glyph: "\u{F0309}"
            text: qsTr("Publish")
            onClicked: backend.act("launch", ["sshPublish"])
        }
        ButtonRow {
            visible: page.sec.tpmHardware === true && page.sec.githubAuth === true
            label: qsTr("Revoke SSH key on GitHub")
            sublabel: qsTr("Remove this or a lost computer's SSH key from GitHub")
            glyph: "\u{F030A}"
            text: qsTr("Revoke")
            onClicked: backend.act("launch", ["sshRevoke"])
        }
    }

    SettingsGroup {
        title: qsTr("Git")
        footer: qsTr("The name and email on your commits. Sign in to GitHub to push without typing a password.")
        SettingRow {
            label: qsTr("Name")
            glyph: "\u{F0004}"
            busy: backend.busy.indexOf("security.gitName") >= 0
            DenField {
                id: gitName
                width: Math.round(260 * ui.scale)
                placeholderText: qsTr("Your Name")
                text: backend.values["security.gitName"] || ""
                onAccepted: if (text.trim() !== backend.values["security.gitName"]) backend.set("security.gitName", text.trim())
                onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => backend.values["security.gitName"] || "")
                Accessible.name: qsTr("Name on your git commits")
            }
        }
        SettingRow {
            label: qsTr("Email")
            glyph: "\u{F01EE}"
            busy: backend.busy.indexOf("security.gitEmail") >= 0
            DenField {
                id: gitEmail
                width: Math.round(260 * ui.scale)
                placeholderText: "you@example.com"
                text: backend.values["security.gitEmail"] || ""
                onAccepted: if (text.trim() !== backend.values["security.gitEmail"]) backend.set("security.gitEmail", text.trim())
                onActiveFocusChanged: if (!activeFocus) text = Qt.binding(() => backend.values["security.gitEmail"] || "")
                Accessible.name: qsTr("Email on your git commits")
            }
        }
        ButtonRow {
            label: qsTr("GitHub")
            sublabel: page.sec.githubAuth === true ? qsTr("Signed in") : qsTr("Not signed in")
            glyph: "\u{F02A4}"
            text: page.sec.githubAuth === true ? qsTr("Sign In Again") : qsTr("Sign In")
            onClicked: backend.act("launch", ["gitSetup"])
        }
    }
}
