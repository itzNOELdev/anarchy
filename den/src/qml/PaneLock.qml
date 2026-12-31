import QtQuick
import QtQuick.Controls

SettingsPage {
    id: page
    configFiles: ["shell", "screensaver"]
    resetPane: "lock"
    pane: "lock"
    title: qsTr("Lock Screen")
    tagline: backend.values["lock.stayAwake"] === true ? qsTr("Staying awake") : backend.values["lock.lockAfter"] !== undefined ? qsTr("Locks after %1").arg(page.idleText(backend.values["lock.lockAfter"])) : ""
    glyph: "\u{F033E}"
    description: qsTr("Decide what is on the lock screen, and when it comes while you are away.")
    lists: ["branding", "avatars", "screensavers"]

    readonly property var idleOptions: {
        return [0, 60, 120, 150, 300, 600, 900, 1200, 1800, 3600].map(s => ({ value: s, text: page.idleText(s) }))
    }
    readonly property var screenOffOptions: [0, 5, 15, 30, 60, 120, 300, 600].map(s => ({ value: s, text: page.idleText(s) }))
    readonly property var sleepOptions: [0, 300, 600, 900, 1800, 3600, 7200].map(s => ({ value: s, text: page.idleText(s) }))
    function idleText(seconds) {
        if (seconds === 0) return qsTr("Never")
        if (seconds >= 3600) return qsTr("%n hours", "", seconds / 3600)
        if (seconds < 60) return qsTr("%n seconds", "", seconds)
        if (seconds % 60 !== 0)
            return qsTr("%1 minutes").arg((seconds / 60).toLocaleString(Qt.locale(), 'f', 1))
        return qsTr("%n minutes", "", seconds / 60)
    }

    SettingsGroup {
        title: qsTr("On the Lock Screen")
        SettingRow {
            label: qsTr("Password hint")
            sublabel: qsTr("Anyone at this computer can read it")
            busy: backend.busy.indexOf("lock.hint") >= 0
            DenField {
                width: ui.s(260)
                maximumLength: 120
                placeholderText: qsTr("None")
                text: backend.values["lock.hint"] || ""
                onAccepted: save()
                // Written for a lock screen, so leaving the field is enough.
                onActiveFocusChanged: {
                    if (activeFocus) return
                    save()
                    text = Qt.binding(() => backend.values["lock.hint"] || "")
                }
                function save() {
                    if (text !== (backend.values["lock.hint"] || "")) backend.set("lock.hint", text)
                }
                Accessible.name: qsTr("Password hint")
            }
        }
        ToggleRow { setting: "lock.picture"; label: qsTr("Your name and picture") }
        ToggleRow {
            setting: "lock.rest"
            label: qsTr("Settle when idle")
            sublabel: qsTr("The time grows, and only your picture stays until you type or move")
        }
        ToggleRow { setting: "lock.media"; label: qsTr("What is playing") }
        ToggleRow {
            setting: "lock.layout"
            label: qsTr("Keyboard layout")
            sublabel: qsTr("Only when you have more than one")
        }
        ToggleRow {
            setting: "lock.power"
            label: qsTr("Power button")
            sublabel: qsTr("Sleep, log out, restart, and shut down, without the password")
        }
        SliderRow {
            setting: "lock.blur"
            label: qsTr("Blur the wallpaper")
            stepSize: 5
            format: v => qsTr("%1%").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        ButtonRow {
            label: qsTr("See it without locking")
            sublabel: qsTr("A click closes it")
            text: qsTr("Show")
            onClicked: backend.act("lock.preview", [])
        }
    }

    SettingsGroup {
        id: picture
        readonly property var avatars: backend.lists.avatars || {}
        title: qsTr("Your Picture")
        footer: qsTr("The login screen and other desktops on this computer show it too.")
        SettingRow {
            label: qsTr("Picture")
            sublabel: qsTr("Without one, the first letter of your name")
            keywords: qsTr("avatar face profile photo user account ferret")
            Image {
                visible: !!picture.avatars.mine
                source: picture.avatars.mine || ""
                width: ui.s(44)
                height: ui.s(44)
                sourceSize: Qt.size(128, 128)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
            }
            DenButton {
                visible: !!picture.avatars.mine
                text: qsTr("Remove")
                flat: true
                onClicked: backend.act("branding.reset", ["picture"], ["avatars"])
            }
            DenButton { text: qsTr("Choose"); onClicked: backend.act("branding.image", ["picture"]) }
        }
        ChoiceRow {
            setting: "lock.pictureShape"
            label: qsTr("Shape")
            options: [
                { value: "theme", text: qsTr("Like your windows' corners") },
                { value: "square", text: qsTr("Square") },
                { value: "rounded", text: qsTr("Rounded") },
                { value: "squircle", text: qsTr("Squircle") },
                { value: "circle", text: qsTr("Circle") }
            ]
        }
        Grid {
            id: grid
            width: parent.width
            topPadding: ui.s(8)
            bottomPadding: ui.s(8)
            leftPadding: ui.s(10)
            rightPadding: ui.s(10)
            spacing: ui.s(10)
            columns: Math.max(3, Math.floor((width - ui.s(10)) / ui.s(80)))
            Repeater {
                model: picture.avatars.own || []
                Rectangle {
                    id: tile
                    required property var modelData
                    width: Math.floor((grid.width - ui.s(20) - (grid.columns - 1) * grid.spacing) / grid.columns)
                    height: width
                    radius: theme.radius
                    color: ui.bg
                    border.width: tileHover.hovered || activeFocus ? 2 : 1
                    border.color: tileHover.hovered || activeFocus ? ui.accent : ui.normalBorder
                    Image {
                        anchors.fill: parent
                        anchors.margins: parent.border.width
                        source: tile.modelData.preview
                        sourceSize: Qt.size(240, 240)
                        asynchronous: true
                        smooth: true
                    }
                    function pick() { backend.act("branding.avatar", ["picture", tile.modelData.name], ["avatars"]) }
                    HoverHandler { id: tileHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: tile.pick() }
                    activeFocusOnTab: true
                    Keys.onReturnPressed: pick()
                    Keys.onSpacePressed: pick()
                    Accessible.role: Accessible.Button
                    Accessible.name: qsTr("Use the %1 picture").arg(tile.modelData.name)
                    Accessible.onPressAction: pick()
                }
            }
        }
    }

    SettingsGroup {
        title: qsTr("While You Are Away")
        footer: qsTr("All of them count from the moment you stop using the keyboard and mouse.")
        ChoiceRow {
            setting: "lock.screensaverAfter"
            label: qsTr("Start the screensaver when idle for")
            options: page.idleOptions
        }
        ChoiceRow {
            setting: "lock.lockAfter"
            label: qsTr("Lock the screen when idle for")
            options: page.idleOptions
        }
        ChoiceRow {
            setting: "lock.screenOff"
            label: qsTr("Once locked, turn the screen off after")
            options: page.screenOffOptions
        }
        ChoiceRow {
            setting: "lock.sleep"
            label: qsTr("Once locked, sleep after")
            options: page.sleepOptions
        }
        ToggleRow {
            setting: "lock.screensaver"
            label: qsTr("Screensaver")
            sublabel: qsTr("When off, the screen goes straight to the lock screen")
        }
    }

    SettingsGroup {
        ToggleRow {
            setting: "lock.stayAwake"
            label: qsTr("Keep the computer awake")
            sublabel: qsTr("Pauses the screensaver and the lock screen until you turn this off")
        }
        ButtonRow {
            label: qsTr("Lock the screen now")
            text: qsTr("Lock")
            onClicked: backend.act("system.lock", [])
        }
    }

    SettingsGroup {
        id: savers
        readonly property var all: backend.lists.screensavers || []
        title: qsTr("Screensavers")
        footer: qsTr("Paste a screensaver's git address to add it; it is downloaded, chosen, and shown.")
        ChoiceRow {
            setting: "lock.screensaverName"
            label: qsTr("Which screensaver")
            options: savers.all.map(s => ({ value: s.slug, text: s.slug === "terminal-effects" ? qsTr("Terminal Effects") : s.name }))
        }
        ButtonRow {
            label: qsTr("See the screensaver now")
            text: qsTr("Show")
            onClicked: backend.act("screensaver.show", [])
        }
        GitAddRow { action: "screensaver.install"; refresh: ["screensavers"] }
        ButtonRow {
            visible: savers.all.some(s => s.git)
            label: qsTr("Update the ones you added")
            text: qsTr("Update")
            onClicked: backend.act("launch", ["screensaversUpdate"], ["screensavers"])
        }
    }

    AddedGroup {
        title: qsTr("Screensavers You Added")
        items: savers.all.filter(s => s.custom)
        action: "screensaver.remove"
        refresh: ["screensavers"]
        stockDetail: qsTr("Your changes to a built-in screensaver")
        stockMessage: qsTr("The built-in screensaver stays; only your changes to it are deleted.")
        message: qsTr("Its folder in ~/.config/anarchy/screensavers is deleted. If it is in use, Terminal Effects takes its place.")
    }

    BrandingGroup {
        which: "screensaver"
        title: qsTr("Screensaver Art")
        footer: qsTr("The screensaver draws this text. Make it from a picture, or write your own.")
    }
}
