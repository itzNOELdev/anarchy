import QtQuick
import QtQuick.Layouts

// How many workspaces the bar shows, and the layout and wallpaper of those
// that have their own. Each is the default until chosen here.
SettingsPage {
    id: page
    pane: ""
    lists: ["workspaces"]
    settings: ["desktop.workspaceCount", "desktop.layout"]

    readonly property var layouts: [
        { value: "default", text: qsTr("Default layout") },
        { value: "dwindle", text: qsTr("Tiling"), glyph: "\u{F2047}", glyphFamily: "anarchy" },
        { value: "floating", text: qsTr("Floating"), glyph: "\u{F2049}", glyphFamily: "anarchy" },
        { value: "scrolling", text: qsTr("Scrolling"), glyph: "\u{F204B}", glyphFamily: "anarchy" },
        { value: "orbit", text: qsTr("Orbit"), glyph: "\u{F204D}", glyphFamily: "anarchy" },
        { value: "grid", text: qsTr("Grid"), glyph: "\u{F204F}", glyphFamily: "anarchy" },
        { value: "atlas", text: qsTr("Atlas"), glyph: "\u{F2051}", glyphFamily: "anarchy" },
        { value: "canvas", text: qsTr("Canvas"), glyph: "\u{F2053}", glyphFamily: "anarchy" },
        { value: "deck", text: qsTr("Deck"), glyph: "\u{F2055}", glyphFamily: "anarchy" },
        { value: "duo", text: qsTr("Duo"), glyph: "\u{F2057}", glyphFamily: "anarchy" },
        { value: "zones", text: qsTr("Zones"), glyph: "\u{F2059}", glyphFamily: "anarchy" }
    ]

    SettingsGroup {
        separated: false
        footer: qsTr("Workspaces past this number show in the bar while they are in use.")
        SliderRow {
            setting: "desktop.workspaceCount"
            label: qsTr("Workspaces that always show")
            from: 1
            to: 10
            stepSize: 1
            live: true
            format: v => Math.round(v).toLocaleString(Qt.locale(), 'f', 0)
        }
    }

    SettingsGroup {
        title: qsTr("Each Workspace")
        footer: qsTr("A workspace without a layout or wallpaper of its own uses the default layout and your usual wallpaper. With several monitors, these hold on each of them.")
        Repeater {
            model: backend.lists.workspaces || []
            delegate: SettingRow {
                id: row
                required property var modelData
                readonly property bool ownWallpaper: modelData.wallpaper !== "default"
                label: qsTr("Workspace %1").arg(modelData.number.toLocaleString(Qt.locale(), 'f', 0))
                sublabel: ownWallpaper ? modelData.name : ""

                Rectangle {
                    visible: row.ownWallpaper
                    anchors.verticalCenter: parent.verticalCenter
                    width: ui.s(44)
                    height: ui.s(28)
                    color: ui.bg
                    Image {
                        anchors.fill: parent
                        source: row.ownWallpaper ? row.modelData.url : ""
                        sourceSize.width: 176
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                }
                DenButton {
                    glyph: "\u{F0156}"
                    visible: row.ownWallpaper
                    bordered: false
                    tooltip: qsTr("Use the usual wallpaper")
                    onClicked: backend.act("workspace.wallpaper.clear", [row.modelData.number], ["workspaces"])
                }
                DenButton {
                    text: qsTr("Wallpaper")
                    tooltip: qsTr("Choose a wallpaper for this workspace")
                    onClicked: backend.act("workspace.wallpaper", [row.modelData.number], ["workspaces"])
                }
                ChoiceBox {
                    // One width, so the buttons beside it line up.
                    width: Math.round(170 * ui.scale)
                    model: page.layouts
                    textRole: "text"
                    valueRole: "value"
                    currentIndex: page.layouts.findIndex(l => l.value === row.modelData.layout)
                    onActivated: backend.act("workspace.layout", [row.modelData.number, currentValue], ["workspaces"])
                    Accessible.name: qsTr("Layout of workspace %1").arg(row.modelData.number)
                }
            }
        }
    }
}
