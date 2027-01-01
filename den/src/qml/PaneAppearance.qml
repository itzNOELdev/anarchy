import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

SettingsPage {
    id: page
    pane: "appearance"
    title: qsTr("Appearance")
    tagline: page.current
    glyph: "\u{F03D8}"
    description: qsTr("Choose a theme for the whole desktop, and how windows and text look.")
    lists: ["themes", "iconSets", "themedApps", "overruled"]
    readonly property var themedApps: backend.lists.themedApps || ({})
    resetPane: "appearance"

    readonly property var themes: backend.lists.themes || []
    readonly property string current: backend.values["appearance.theme"] || ""
    readonly property bool switching: backend.busy.indexOf("appearance.theme") >= 0
    readonly property var iconSets: backend.lists.iconSets || []
    readonly property string currentIcons: backend.values["appearance.icons"] || ""
    readonly property var percent: v => qsTr("%1%").arg(v.toLocaleString(Qt.locale(), 'f', v % 1 ? 1 : 0))
    readonly property bool switchingIcons: backend.busy.indexOf("appearance.icons") >= 0

    SettingsGroup {
        title: qsTr("Theme")
        OverruledRow {}
        footer: page.switching ? qsTr("Applying “%1” to the desktop…").arg(page.current)
                               : qsTr("A theme sets the colors, wallpaper, and fonts of everything at once.")
        // The current theme, opening the gallery of all of them on a page of
        // its own.
        SettingRow {
            id: themeRow
            label: page.current
            sublabel: qsTr("%n themes installed", "", page.themes.length)
            clickable: true
            busy: page.switching
            activeFocusOnTab: true
            onActivated: win.openSub("AppearanceThemes", qsTr("Themes"))
            Keys.onReturnPressed: activated()
            Keys.onSpacePressed: activated()
            // Room for the preview beside the label, and for the label, the
            // preview, and the button when they stack in a narrow window.
            implicitHeight: Math.max(Math.round(90 * ui.scale), naturalHeight)
            Rectangle {
                width: Math.round(120 * ui.scale)
                height: Math.round(72 * ui.scale)
                radius: theme.radius
                color: ui.bg
                border.width: 1
                border.color: ui.normalBorder
                clip: true
                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: (page.themes.find(t => t.current) || {}).preview || ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 240
                    asynchronous: true
                }
            }
            DenButton {
                text: qsTr("Browse Themes")
                anchors.verticalCenter: parent.verticalCenter
                onClicked: themeRow.activated()
            }
        }
        ButtonRow {
            label: qsTr("Refresh current theme")
            sublabel: qsTr("Re-renders theme templates for apps and the shell")
            text: qsTr("Refresh")
            busy: backend.busy.indexOf("theme.refresh") >= 0
            onClicked: backend.act("theme.refresh", [], ["themes"])
        }
    }

    SettingsGroup {
        title: qsTr("Icon Set")
        footer: page.switchingIcons ? qsTr("Applying “%1” icons…").arg(page.currentIcons)
                                    : qsTr("An icon set changes app icons across the dock and app launcher.")
        SettingRow {
            id: iconRow
            label: page.currentIcons
            sublabel: qsTr("%n icon sets installed", "", page.iconSets.length)
            clickable: true
            busy: page.switchingIcons
            activeFocusOnTab: true
            onActivated: win.openSub("AppearanceIcons", qsTr("Icon Sets"))
            Keys.onReturnPressed: activated()
            Keys.onSpacePressed: activated()
            implicitHeight: Math.max(Math.round(90 * ui.scale), naturalHeight)
            Rectangle {
                width: Math.round(120 * ui.scale)
                height: Math.round(72 * ui.scale)
                radius: theme.radius
                color: ui.bg
                border.width: 1
                border.color: ui.normalBorder
                clip: true
                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    visible: source.toString().length > 0
                    source: (page.iconSets.find(i => i.current) || {}).preview || ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 240
                    asynchronous: true
                }
                PaneIcon {
                    anchors.centerIn: parent
                    visible: !((page.iconSets.find(i => i.current) || {}).preview)
                    glyph: "\u{F0831}"
                    tint: ui.muted
                    size: ui.display
                }
            }
            DenButton {
                text: qsTr("Browse Icon Sets")
                anchors.verticalCenter: parent.verticalCenter
                onClicked: iconRow.activated()
            }
        }
    }

    SettingsGroup {
        NavRow {
            label: qsTr("Mouse Cursors")
            glyph: "\u{F01C0}"
            detail: backend.values["appearance.cursors"] || ""
            onOpen: win.openSub("AppearanceCursors", qsTr("Mouse Cursors"))
        }
    }

    SettingsGroup {
        title: qsTr("Windows")
        ChoiceRow {
            setting: "appearance.corners"
            label: qsTr("Window corners")
            keywords: qsTr("rounded sharp round square")
            options: [
                { value: "theme", text: qsTr("As the theme sets them") },
                { value: "sharp", text: qsTr("Sharp") },
                { value: "rounded", text: qsTr("Rounded") },
                { value: "custom", text: qsTr("Custom") }
            ]
        }
        SliderRow {
            visible: backend.values["appearance.corners"] === "custom"
            setting: "desktop.rounding"
            label: qsTr("Corner radius")
            to: 20
            format: v => qsTr("%1 px").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        ChoiceRow {
            setting: "appearance.transparency"
            label: qsTr("Window transparency")
            options: [
                { value: "opaque", text: qsTr("Opaque") },
                { value: "transparent", text: qsTr("Transparent") },
                { value: "glassy", text: qsTr("Glassy") }
            ]
        }
        SliderRow {
            visible: backend.values["appearance.transparency"] === "glassy"
            setting: "appearance.opacityGlassy"
            label: qsTr("How solid windows are")
            from: 20
            format: page.percent
        }
        SliderRow {
            visible: backend.values["appearance.transparency"] === "transparent"
            setting: "appearance.opacityActive"
            label: qsTr("The window in use")
            sublabel: qsTr("How solid terminals, Files, and windows you made see-through are")
            from: 50
            stepSize: 0.5
            format: page.percent
        }
        SliderRow {
            visible: backend.values["appearance.transparency"] === "transparent"
            setting: "appearance.opacityInactive"
            label: qsTr("The other windows")
            from: 50
            stepSize: 0.5
            format: page.percent
        }
        ToggleRow {
            setting: "appearance.blur"
            label: qsTr("Blur")
            sublabel: qsTr("Behind Glassy windows, the Glassy bar, and the dock")
        }
        ToggleRow {
            setting: "appearance.animations"
            label: qsTr("Animations")
            sublabel: qsTr("Turn this and blur off to keep a computer without a graphics card quick")
        }
        ToggleRow {
            setting: "desktop.shadow"
            label: qsTr("Shadows under windows")
        }
    }

    SettingsGroup {
        id: motionGroup
        readonly property bool off: backend.values["appearance.animations"] === false
        title: qsTr("Motion")
        footer: qsTr("For app windows, and for the panels, menus, and dialogs of the bar and Reynard's apps.")
        ChoiceRow {
            setting: "appearance.motion"
            label: qsTr("Speed")
            sublabel: motionGroup.off ? qsTr("Off while animations are off") : ""
            options: {
                const list = [
                    { value: "instant", text: qsTr("Instant") },
                    { value: "fast", text: qsTr("Fast") },
                    { value: "default", text: qsTr("Standard") },
                    { value: "relaxed", text: qsTr("Relaxed") }
                ]
                return value === "custom" ? list.concat([{ value: "custom", text: qsTr("Custom") }]) : list
            }
        }
        SliderRow {
            setting: "appearance.motionOpen"
            label: qsTr("Panels open in")
            to: 500
            stepSize: 10
            format: v => qsTr("%1 ms").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            setting: "appearance.motionClose"
            label: qsTr("Panels close in")
            to: 500
            stepSize: 10
            format: v => qsTr("%1 ms").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            setting: "appearance.motionSize"
            label: qsTr("Size panels grow from")
            from: 90
            to: 100
            format: v => qsTr("%1%").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            setting: "appearance.motionWindowOpen"
            label: qsTr("App windows open in")
            to: 1000
            stepSize: 10
            format: v => qsTr("%1 ms").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            setting: "appearance.motionWindowClose"
            label: qsTr("App windows close in")
            to: 1000
            stepSize: 10
            format: v => qsTr("%1 ms").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SettingRow {
            label: qsTr("See how it feels")
            DenButton { text: qsTr("Try It"); onClicked: motionSample.open() }
        }
    }

    DenDialog {
        id: motionSample
        title: qsTr("This is how a dialog opens")
        acceptText: qsTr("Close")
        showReject: false
    }

    // Reynard themes these apps too when it can; each can keep its own.
    SettingsGroup {
        title: qsTr("Other Apps")
        footer: qsTr("Turn one off to keep the theme you chose in that app. It takes effect the next time the theme changes.")
        ToggleRow { setting: "appearance.themeGtk"; label: qsTr("Theme GTK apps") }
        ToggleRow { visible: !!page.themedApps.code; setting: "appearance.themeVscode"; label: qsTr("Theme VS Code") }
        ToggleRow { visible: !!page.themedApps.cursor; setting: "appearance.themeCursor"; label: qsTr("Theme Grok Build") }
        ToggleRow { visible: !!page.themedApps.codium; setting: "appearance.themeCodium"; label: qsTr("Theme VSCodium") }
        ToggleRow { visible: !!page.themedApps.rscode; setting: "appearance.themeRscode"; label: qsTr("Theme RSCode") }
        ToggleRow { visible: !!page.themedApps.zed; setting: "appearance.themeZed"; label: qsTr("Theme Zed") }
        ToggleRow { visible: !!page.themedApps.sublime; setting: "appearance.themeSublime"; label: qsTr("Theme Sublime Text") }
        ToggleRow { visible: !!page.themedApps.firefox; setting: "appearance.themeFirefox"; label: qsTr("Theme Firefox") }
        ToggleRow { visible: !!page.themedApps.zen; setting: "appearance.themeZen"; label: qsTr("Theme Zen Browser") }
        ToggleRow {
            visible: !!page.themedApps.herdr
            setting: "appearance.themeSync"
            label: qsTr("Send theme changes to your herdr machines")
        }
    }


}
