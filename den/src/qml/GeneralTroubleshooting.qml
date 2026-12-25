import QtQuick
import QtQuick.Layouts

// When something misbehaves: restart a part of the desktop, or put a config
// back to Anarchy's.
SettingsPage {
    id: page
    pane: ""
    lists: ["system", "hardware"]

    readonly property var sys: backend.lists.system || ({})
    readonly property var hw: backend.lists.hardware || ({})

    SettingsGroup {
        separated: false
        title: qsTr("Restart")
        footer: qsTr("Restarting a part fixes most hiccups without logging out. Some open a terminal to show what they do.")
        Repeater {
            model: [
                { label: qsTr("The bar and notifications"), glyph: "\u{F06EB}", action: "restart.shell" },
                { label: qsTr("Browser"), glyph: "\u{F059F}", action: "restart.browser" },
                { label: qsTr("Sound"), glyph: "\u{F057E}", launch: "restartAudio" },
                { label: qsTr("Wi-Fi"), glyph: "\u{F05A9}", launch: "restartWifi" },
                { label: qsTr("Bluetooth"), glyph: "\u{F00AF}", launch: "restartBluetooth" },
                { label: qsTr("Trackpad"), glyph: "\u{F037D}", launch: "restartTrackpad" },
                { label: qsTr("Night Shift"), glyph: "\u{F0594}", action: "restart.nightLight" }
            ]
            delegate: ButtonRow {
                required property var modelData
                label: modelData.label
                glyph: modelData.glyph
                text: qsTr("Restart")
                onClicked: modelData.action ? backend.act(modelData.action, []) : backend.act("launch", [modelData.launch])
            }
        }
    }

    SettingsGroup {
        title: qsTr("Edit by Hand")
        footer: qsTr("Opens a config file in your editor. Hyprland applies its files as soon as you save.")
        Repeater {
            model: [
                { label: "hyprland.lua", detail: qsTr("Hyprland's main file"), file: "hyprland" },
                { label: "bindings.lua", detail: qsTr("Keyboard shortcuts"), file: "bindings" },
                { label: "input.lua", detail: qsTr("Keyboard and mouse"), file: "input" },
                { label: "looknfeel.lua", detail: qsTr("Gaps, borders, and animations"), file: "looknfeel" },
                { label: "monitors.lua", detail: qsTr("Displays"), file: "monitors" },
                { label: "autostart.lua", detail: qsTr("Programs started at login"), file: "autostart" },
                { label: "hyprsunset.conf", detail: qsTr("Night Shift"), file: "hyprsunset" },
                { label: "shell.json", detail: qsTr("The bar, dock, and idle times"), file: "shell" }
            ]
            delegate: ButtonRow {
                required property var modelData
                label: modelData.label
                sublabel: modelData.detail
                text: qsTr("Open…")
                onClicked: backend.act("edit", [modelData.file])
            }
        }
    }

    SettingsGroup {
        title: qsTr("Reset to Anarchy's Defaults")
        footer: qsTr("Puts a config back the way Anarchy ships it, after saving yours as a backup beside it. Settings' own changes come back on their own.")
        Repeater {
            model: [
                { label: qsTr("Hyprland"), detail: qsTr("Keybindings, monitors, input, and look in ~/.config/hypr"), launch: "refreshHyprland", show: true },
                { label: qsTr("The bar and shell"), detail: qsTr("shell.json: the bar's layout, plugins, and idle times"), launch: "refreshShell", show: true },
                { label: qsTr("Dock"), detail: qsTr("Pinned apps, position, and visibility"), launch: "refreshDock", show: true },
                { label: qsTr("Night Shift"), detail: qsTr("hyprsunset.conf"), launch: "refreshHyprsunset", show: true },
                { label: qsTr("Tmux"), detail: qsTr("~/.config/tmux"), launch: "refreshTmux", show: true },
                { label: "Herdr", detail: qsTr("~/.config/herdr"), launch: "refreshHerdr", show: page.sys.herdr === true },
                { label: qsTr("Chromium flags"), detail: qsTr("~/.config/chromium-flags.conf"), launch: "refreshChromium", show: page.sys.chromium === true }
            ]
            delegate: ButtonRow {
                required property var modelData
                visible: modelData.show
                label: modelData.label
                sublabel: modelData.detail
                text: qsTr("Reset…")
                onClicked: { reset.item = modelData; reset.open() }
            }
        }
    }

    SettingsGroup {
        title: qsTr("Diagnostics")
        ButtonRow {
            label: qsTr("Hardware check")
            sublabel: qsTr("Check Wi-Fi, Bluetooth, audio, display, touchpad, graphics, and battery")
            glyph: "\u{F079B}"
            text: qsTr("Run Check…")
            onClicked: backend.act("launch", ["rollcall"])
        }
        ButtonRow {
            visible: page.hw.uefi === true
            label: qsTr("Reboot to BIOS")
            sublabel: qsTr("Restart into the UEFI firmware setup")
            glyph: "\u{F061A}"
            text: qsTr("Reboot…")
            onClicked: firmwareDialog.open()
        }
    }

    DenDialog {
        id: reset
        property var item: ({ label: "", launch: "" })
        title: qsTr("Reset %1 to Anarchy's defaults?").arg(item.label)
        acceptText: qsTr("Reset")
        onAccepted: backend.act("launch", [item.launch])
        Text {
            Layout.fillWidth: true
            text: qsTr("Your current config is kept as a backup beside the new one, so you can copy anything back.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }

    DenDialog {
        id: firmwareDialog
        title: qsTr("Reboot to BIOS?")
        acceptText: qsTr("Reboot")
        onAccepted: backend.act("system.firmware", [])
        Text {
            Layout.fillWidth: true
            text: qsTr("This computer will restart straight into its UEFI firmware setup. Save any open work first.")
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
