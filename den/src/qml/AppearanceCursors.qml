import QtQuick

// Every mouse cursor set, drawn in the theme's colors, to pick from.
SetGallery {
    id: page
    lists: ["cursorSets"]
    setting: "appearance.cursors"
    sets: backend.lists.cursorSets || []
    glyph: "\u{F01C0}"
    about: qsTr("Anarchy's sets follow the theme's colors. Cursors installed by other means keep their own.")
    applying: qsTr("Applying the “%1” cursor…").arg(page.current)

    SettingsGroup {
        id: shakeGroup
        readonly property bool on: backend.values["appearance.cursorShake"] === true
        title: qsTr("Shake to Find")
        footer: qsTr("Paused while an app is fullscreen or a mouse button is held down.")
        ToggleRow {
            setting: "appearance.cursorShake"
            label: qsTr("Shake the mouse to find the cursor")
            sublabel: qsTr("It grows while you shake, then shrinks back")
        }
        SliderRow {
            visible: shakeGroup.on
            setting: "appearance.cursorShakeSize"
            label: qsTr("Size when shaken")
            from: 2
            to: 6
            stepSize: 0.5
            format: v => qsTr("%1×").arg(v.toLocaleString(Qt.locale(), 'f', v % 1 ? 1 : 0))
        }
        ChoiceRow {
            visible: shakeGroup.on
            setting: "appearance.cursorShakeEffort"
            label: qsTr("Shake needed")
            options: [
                { value: "light", text: qsTr("Light") },
                { value: "medium", text: qsTr("Medium") },
                { value: "hard", text: qsTr("Hard") }
            ]
        }
    }

    SettingsGroup {
        title: qsTr("Movement")
        footer: qsTr("How the cursor leans as you move it. It stands up again when you stop.")
        ChoiceRow {
            setting: "appearance.cursorEffect"
            label: qsTr("Effect")
            options: [
                { value: "none", text: qsTr("None") },
                { value: "tilt", text: qsTr("Tilt") },
                { value: "rotate", text: qsTr("Rotate") },
                { value: "stretch", text: qsTr("Stretch") }
            ]
        }
        ToggleRow {
            visible: page.current === "Kite"
            setting: "appearance.cursorMelt"
            label: qsTr("Melt Kite's shapes into each other")
            sublabel: qsTr("Otherwise one takes the other's place at once")
        }
    }

    SettingsGroup {
        title: qsTr("Add a Cursor Set")
        footer: qsTr("Paste a cursor set's git address; it is downloaded and applied.")
        GitAddRow { action: "cursors.install"; refresh: ["cursorSets"] }
    }

    AddedGroup {
        title: qsTr("Cursor Sets You Added")
        items: page.sets.filter(s => s.custom)
        action: "cursors.remove"
        refresh: ["cursorSets"]
        message: qsTr("Its folder in ~/.config/anarchy/cursors is deleted. If it is in use, Kite takes its place.")
    }
}
