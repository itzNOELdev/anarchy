import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes

// Every installed theme, as previews to pick from.
SettingsPage {
    id: page
    pane: "appearance"
    lists: ["themes", "themeTimes"]

    readonly property var themes: backend.lists.themes || []
    readonly property string current: backend.values["appearance.theme"] || ""
    readonly property string mode: backend.values["appearance.themeMode"] || "dark"
    readonly property var times: backend.lists.themeTimes || ({})
    readonly property bool switching: backend.busy.indexOf("appearance.theme") >= 0

    SettingsGroup {
        title: ""
        footer: page.mode === "auto" ? qsTr("Themes with both are light by day and dark by night. A change waits while something is fullscreen.")
                                     : qsTr("For themes with both, shown split in two below. The others are only ever dark or light.")
        SettingRow {
            label: qsTr("Dark or light")
            busy: backend.busy.indexOf("appearance.themeMode") >= 0
            HalfSwitch {
                value: page.mode
                onPicked: value => backend.set("appearance.themeMode", value)
            }
        }
        HalfTimeRow {
            visible: page.mode === "auto"
            label: qsTr("Light from")
            setting: "appearance.lightFrom"
            sun: "sunrise"
            sunText: page.times.sunrise ? qsTr("Sunrise (%1)").arg(page.times.sunrise) : qsTr("Sunrise")
            usual: "07:00"
        }
        HalfTimeRow {
            visible: page.mode === "auto"
            label: qsTr("Dark from")
            setting: "appearance.darkFrom"
            sun: "sunset"
            sunText: page.times.sunset ? qsTr("Sunset (%1)").arg(page.times.sunset) : qsTr("Sunset")
            usual: "19:00"
        }
    }

    SettingsGroup {
        title: ""
        separated: false
        footer: page.switching ? qsTr("Applying “%1” to the desktop…").arg(page.current)
                               : qsTr("A theme sets the colors, wallpaper, and fonts of everything at once.")

        Item {
            width: parent.width
            implicitHeight: grid.implicitHeight + 24

            GridLayout {
                id: grid
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: ui.s(12)
                columns: Math.max(2, Math.floor(width / 150))
                columnSpacing: 10
                rowSpacing: 12

                Repeater {
                    model: page.themes
                    delegate: ColumnLayout {
                        id: tile
                        required property var modelData
                        readonly property bool selected: modelData.name === page.current
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: ui.s(6)

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: width * 0.6
                            radius: theme.radius
                            color: ui.bg
                            border.width: tile.selected ? 3 : (themeHover.hovered || tile.activeFocus ? 2 : 1)
                            border.color: tile.selected ? ui.accent : themeHover.hovered || tile.activeFocus ? ui.muted : ui.normalBorder
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: parent.border.width
                                source: tile.modelData.preview
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 320
                                smooth: true
                            }
                            // The light half's side of a slanted edge.
                            Image {
                                id: lightPicture
                                anchors.fill: parent
                                anchors.margins: parent.border.width
                                source: tile.modelData.lightPreview || ""
                                visible: status === Image.Ready
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 320
                                smooth: true
                                layer.enabled: visible
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: lightSide
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1
                                }
                            }
                            Item {
                                id: lightSide
                                anchors.fill: lightPicture
                                visible: false
                                layer.enabled: lightPicture.visible
                                Shape {
                                    anchors.fill: parent
                                    preferredRendererType: Shape.CurveRenderer
                                    ShapePath {
                                        strokeWidth: -1
                                        fillColor: "white"
                                        startX: lightSide.width * 0.62
                                        startY: 0
                                        PathLine { x: lightSide.width; y: 0 }
                                        PathLine { x: lightSide.width; y: lightSide.height }
                                        PathLine { x: lightSide.width * 0.38; y: lightSide.height }
                                    }
                                }
                            }
                            Spinner {
                                anchors.centerIn: parent
                                running: tile.selected && page.switching
                                visible: running
                            }
                            HoverHandler { id: themeHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: backend.set("appearance.theme", tile.modelData.name) }
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: tile.modelData.name
                            color: tile.selected ? ui.fg : ui.muted
                            font.pixelSize: ui.small
                            font.weight: tile.selected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }
                        activeFocusOnTab: true
                        Keys.onReturnPressed: backend.set("appearance.theme", modelData.name)
                        Keys.onSpacePressed: backend.set("appearance.theme", modelData.name)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.name
                    }
                }
            }
        }
    }


    SettingsGroup {
        title: qsTr("Add a Theme")
        footer: qsTr("Paste the theme's git address; it is downloaded and applied.")
        GitAddRow { action: "theme.install"; refresh: ["themes"] }
    }

    AddedGroup {
        title: qsTr("Themes You Added")
        items: page.themes.filter(t => t.custom)
        action: "theme.remove"
        refresh: ["themes"]
        stockDetail: qsTr("Your changes to a built-in theme")
        stockMessage: qsTr("The built-in theme stays; only your changes to it are deleted.")
        message: qsTr("Its folder in ~/.config/reynard/themes is deleted.")
        currentHint: qsTr("Switch to another theme first")
    }
}
