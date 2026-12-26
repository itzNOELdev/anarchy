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
