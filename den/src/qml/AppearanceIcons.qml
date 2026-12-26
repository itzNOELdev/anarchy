import QtQuick

// Every installed icon set, as previews to pick from.
SetGallery {
    id: page
    lists: ["iconSets"]
    setting: "appearance.icons"
    sets: backend.lists.iconSets || []
    glyph: "\u{F0831}"
    about: qsTr("An icon set changes app icons across the dock and app launcher.")
    applying: qsTr("Applying “%1” icons…").arg(page.current)

    SettingsGroup {
        title: qsTr("Add an Icon Set")
        footer: qsTr("Paste an icon set's git address; it is downloaded and applied.")
        GitAddRow { action: "icons.install"; refresh: ["iconSets"] }
    }

    AddedGroup {
        title: qsTr("Icon Sets You Added")
        items: page.sets.filter(s => s.custom)
        action: "icons.remove"
        refresh: ["iconSets"]
        stockDetail: qsTr("Your changes to a built-in icon set")
        stockMessage: qsTr("The built-in icon set stays; only your changes to it are deleted.")
        message: qsTr("Its folder in ~/.config/anarchy/icons is deleted.")
        currentHint: qsTr("Switch to another icon set first")
    }
}
