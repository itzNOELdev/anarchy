import QtQuick

// Every installed icon set, as previews to pick from.
SetGallery {
    id: page
    lists: ["iconSets", "iconMatch", "apps"]
    readonly property var match: backend.lists.iconMatch || {}
    readonly property bool canMatch: match.supported !== false
    setting: "appearance.icons"
    sets: backend.lists.iconSets || []
    glyph: "\u{F0831}"
    about: qsTr("An icon set changes app icons across the dock and app launcher.")
    applying: qsTr("Applying “%1” icons…").arg(page.current)

    SettingsGroup {
        SettingRow {
            id: matchRow
            readonly property bool on: !!backend.values["appearance.matchIcons"]
            function flip() { if (page.canMatch) backend.set("appearance.matchIcons", !on) }
            label: qsTr("Match other apps to the theme")
            sublabel: page.canMatch ? qsTr("Recolors apps that have no icon in this set. Some may look a little off.")
                                    : qsTr("“%1” doesn't recolor other apps. Papercraft does.").arg(page.current)
            busy: backend.busy.indexOf("appearance.matchIcons") >= 0
            dimmed: !page.canMatch
            onActivated: flip()
            Text {
                text: qsTr("Experimental")
                color: ui.muted
                font.family: ui.font
                font.pixelSize: ui.caption
                anchors.verticalCenter: parent.verticalCenter
            }
            DenToggle {
                checked: matchRow.on && page.canMatch
                interactive: page.canMatch
                onToggled: matchRow.flip()
                Accessible.role: Accessible.CheckBox
                Accessible.name: matchRow.label
                Accessible.checked: checked
            }
        }
    }

    SettingsGroup {
        id: keep
        visible: page.canMatch && !!backend.values["appearance.matchIcons"]
        title: qsTr("Keep original icons for")
        readonly property var kept: page.match.kept || []
        Repeater {
            model: keep.kept
            delegate: SettingRow {
                required property var modelData
                label: modelData.name
                DenButton {
                    glyph: "\u{F01B4}"
                    bordered: false
                    tooltip: qsTr("Match %1 to the theme").arg(modelData.name)
                    onClicked: backend.act("icons.match", [modelData.id], ["iconMatch"])
                }
            }
        }
        SettingRow {
            label: qsTr("An app")
            ChoiceBox {
                id: app
                maxWidth: Math.round(240 * ui.scale)
                model: (backend.lists.apps || []).filter(a => !keep.kept.some(k => k.id === a.id))
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose an app")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("App that keeps its own icon")
            }
            DenButton {
                text: qsTr("Add")
                enabled: app.currentIndex >= 0
                onClicked: backend.act("icons.keep", [app.currentValue], ["iconMatch"])
            }
        }
    }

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
        message: qsTr("Its folder in ~/.config/reynard/icons is deleted.")
        currentHint: qsTr("Switch to another icon set first")
    }
}
