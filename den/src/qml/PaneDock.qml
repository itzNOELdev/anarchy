import QtQuick
import QtQuick.Controls

SettingsPage {
    id: page
    configFiles: ["shell"]
    pane: "dock"
    title: qsTr("Dock & Launcher")
    tagline: page.dockOff ? qsTr("Dock off") : qsTr("%n pinned apps", "", page.pinned.length)
    glyph: "\u{F10A9}"
    description: qsTr("Place the dock, pin apps to it, and choose how the app launcher looks.")

    lists: ["dock", "apps"]
    readonly property var pinned: backend.lists.dock || []
    readonly property bool dockOff: backend.values["desktop.dockVisibility"] === "off"

    function percent(v) { return qsTr("%1%").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0)) }
    readonly property var sides: [
        { value: "top", text: qsTr("Top") }, { value: "bottom", text: qsTr("Bottom") },
        { value: "left", text: qsTr("Left") }, { value: "right", text: qsTr("Right") }
    ]

    SettingsGroup {
        title: qsTr("Dock")
        footer: qsTr("The dock gives quick access to your pinned and running apps.")
        ChoiceRow {
            setting: "desktop.dockVisibility"
            label: qsTr("Show the dock")
            menuWidth: ui.s(240)
            options: [
                { value: "always", text: qsTr("Always") },
                { value: "floating", text: qsTr("Floating over windows") },
                { value: "smart", text: qsTr("Smart hide") },
                { value: "first-app", text: qsTr("Until a window opens") },
                { value: "hidden", text: qsTr("At the screen edge") },
                { value: "off", text: qsTr("Off") }
            ]
        }
        ChoiceRow {
            setting: "desktop.dockPosition"
            label: qsTr("Position on screen")
            options: page.sides
            dimmed: page.dockOff
        }
        ChoiceRow {
            setting: "desktop.dockBackground"
            label: qsTr("Dock background")
            dimmed: page.dockOff
            options: [
                { value: "auto", text: qsTr("Automatic") },
                { value: "glassy", text: qsTr("Glassy") },
                { value: "opaque", text: qsTr("Opaque") },
                { value: "none", text: qsTr("Clear") }
            ]
        }
        ToggleRow {
            setting: "desktop.dockPreviews"
            label: qsTr("Window previews")
            sublabel: qsTr("Shows an app's windows when the pointer is on its icon")
            dimmed: page.dockOff
        }
        ToggleRow {
            setting: "desktop.dockBadges"
            label: qsTr("Notification badges")
            sublabel: qsTr("Counts what an app has sent since you last used it")
            dimmed: page.dockOff
        }
        ToggleRow {
            setting: "desktop.dockTrash"
            label: qsTr("Trash in the dock")
            dimmed: page.dockOff
        }
    }

    SettingsGroup {
        title: qsTr("Pinned Apps")
        Repeater {
            model: page.pinned
            delegate: SettingRow {
                required property var modelData
                required property int index
                label: modelData.name
                                DenButton {
                    glyph: "\u{F0143}"
                    bordered: false
                    enabled: index > 0
                    tooltip: qsTr("Move up")
                    onClicked: {
                        const ids = page.pinned.map(p => p.id)
                        ids.splice(index - 1, 0, ids.splice(index, 1)[0])
                        backend.act("dock.order", ids, ["dock"])
                    }
                }
                DenButton {
                    glyph: "\u{F0156}"
                    bordered: false
                    tooltip: qsTr("Unpin")
                    onClicked: backend.act("dock.unpin", [modelData.id], ["dock"])
                }
            }
        }
        SettingRow {
            label: qsTr("Pin an app")
            ChoiceBox {
                id: pinApp
                maxWidth: Math.round(240 * ui.scale)
                model: (backend.lists.apps || []).filter(a => !page.pinned.some(p => p.id === a.id))
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose an app")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("App to pin")
            }
            DenButton {
                text: qsTr("Pin")
                enabled: pinApp.currentIndex >= 0
                onClicked: backend.act("dock.pin", [pinApp.currentValue], ["dock"])
            }
        }
    }

    SettingsGroup {
        title: qsTr("Dock Size")
        SliderRow {
            setting: "desktop.dockSize"
            label: qsTr("Size")
            dimmed: page.dockOff || value === undefined
            from: 50
            to: 200
            stepSize: 5
            live: true
            format: page.percent
        }
        SliderRow {
            setting: "desktop.dockSpacing"
            label: qsTr("Icon spacing")
            sublabel: qsTr("The gap between the icons")
            dimmed: page.dockOff || value === undefined
            from: 25
            to: 200
            stepSize: 5
            live: true
            format: page.percent
        }
        SliderRow {
            setting: "desktop.dockPadding"
            label: qsTr("Padding")
            sublabel: qsTr("How far the glass reaches past the icons")
            dimmed: page.dockOff || value === undefined
            from: 50
            to: 200
            stepSize: 5
            live: true
            format: page.percent
        }
        SliderRow {
            setting: "desktop.dockMagnification"
            label: qsTr("Magnification")
            sublabel: qsTr("How large the icon under the pointer grows")
            dimmed: page.dockOff || value === undefined
            from: 100
            to: 200
            stepSize: 5
            live: true
            format: v => v <= 100 ? qsTr("Off") : page.percent(v)
        }
    }

    SettingsGroup {
        id: launcher
        title: qsTr("App Launcher")
        readonly property string style: backend.values["desktop.launcherStyle"] || "compact"
        readonly property bool lines: style === "list" || style === "details"
        ChoiceRow {
            setting: "desktop.launcherStyle"
            label: qsTr("Style")
            sublabel: ({ compact: qsTr("A small grid that starts with your recent apps"),
                         grid: qsTr("A large grid of every app"),
                         list: qsTr("One app to a line, like the Anarchy menu"),
                         details: qsTr("A list, with the app's windows and actions beside it"),
                         drawer: qsTr("A grid that rises from the dock, with categories") })[launcher.style] || ""
            options: [
                { value: "compact", text: qsTr("Compact grid") },
                { value: "grid", text: qsTr("Large grid") },
                { value: "list", text: qsTr("List") },
                { value: "details", text: qsTr("List with details") },
                { value: "drawer", text: qsTr("Dock drawer") }
            ]
        }
        SliderRow {
            setting: "desktop.launcherIconSize"
            label: qsTr("Icon size")
            from: 50
            to: 200
            stepSize: 5
            format: page.percent
        }
        ChoiceRow {
            visible: !launcher.lines
            setting: "desktop.launcherColumns"
            label: qsTr("Apps in a row")
            options: [{ value: "auto", text: qsTr("Automatic") }].concat([3, 4, 5, 6, 7, 8, 9, 10].map(n => ({ value: String(n), text: n.toLocaleString(Qt.locale(), 'f', 0) })))
        }
        ToggleRow {
            setting: "desktop.launcherRecent"
            label: qsTr("Recent apps first")
        }
        ToggleRow {
            setting: "desktop.launcherCategories"
            label: qsTr("Categories")
            sublabel: qsTr("Work, media, games and system; Tab goes through them")
        }
        ToggleRow {
            visible: !launcher.lines
            setting: "desktop.launcherNames"
            label: qsTr("Names under the icons")
        }
    }

    SettingsGroup {
        ButtonRow {
            label: qsTr("Restore default dock")
            sublabel: qsTr("Resets everything about the dock, and the pinned apps")
            text: qsTr("Restore Defaults")
            onClicked: backend.act("dock.defaults", [], ["dock"], "dock")
        }
    }
}
