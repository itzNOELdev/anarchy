import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Sets of one kind (icons, cursors) as pictures to pick from. An item is
// {name, preview, current}, and picking one sets `setting` to its name.
SettingsPage {
    id: page
    pane: "appearance"
    property string setting
    property var sets: []
    property string glyph
    property string about
    property string applying
    readonly property string current: backend.values[setting] || ""
    readonly property bool switching: backend.busy.indexOf(setting) >= 0

    SettingsGroup {
        title: ""
        separated: false
        footer: page.switching ? page.applying : page.about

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
                    model: page.sets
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
                            border.width: tile.selected ? 3 : (iconHover.hovered || tile.activeFocus ? 2 : 1)
                            border.color: tile.selected ? ui.accent : iconHover.hovered || tile.activeFocus ? ui.muted : ui.normalBorder
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: parent.border.width
                                visible: !!tile.modelData.preview
                                source: tile.modelData.preview || ""
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                sourceSize.width: 320
                                smooth: true
                            }
                            PaneIcon {
                                anchors.centerIn: parent
                                visible: !tile.modelData.preview
                                glyph: page.glyph
                                tint: tile.selected ? ui.accent : ui.muted
                                size: ui.display
                            }
                            Spinner {
                                anchors.centerIn: parent
                                running: tile.selected && page.switching
                                visible: running
                            }
                            HoverHandler { id: iconHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: backend.set(page.setting, tile.modelData.name) }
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
                        Keys.onReturnPressed: backend.set(page.setting, modelData.name)
                        Keys.onSpacePressed: backend.set(page.setting, modelData.name)
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: modelData.name
                    }
                }
            }
        }
    }
}
