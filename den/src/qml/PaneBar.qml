import QtQuick
import QtQuick.Layouts

// What sits on the bar and where. Moves go through `anarchy bar move` and
// adding and removing through `anarchy plugin enable/disable`, so the shell
// stays the one that writes its layout.
SettingsPage {
    id: page
    configFiles: ["shell"]
    resetPane: "bar"
    pane: "bar"
    title: qsTr("Bar")
    tagline: qsTr("%n widgets", "", page.placedCount)
    glyph: "\u{F1513}"
    description: qsTr("Choose what the bar shows and arrange it. Changes appear on the bar right away.")
    lists: ["bar", "hardware"]

    readonly property var bar: backend.lists.bar || ({})
    readonly property var sections: bar.sections || ({})
    readonly property var available: bar.available || []
    readonly property var bars: bar.bars || []
    readonly property string activeBar: bar.activeBar || "anarchy.bar"
    readonly property bool working: ["bar.move", "bar.add", "bar.remove", "bar.use", "bar.resetBar", "bar.defaults"].some(a => backend.busy.indexOf(a) >= 0)
    readonly property var order: ["left", "centerBegin", "center", "centerEnd", "right", "tray"]
    readonly property var sectionNames: ({
        left: qsTr("Left"), centerBegin: qsTr("Center, before the clock"), center: qsTr("Center"),
        centerEnd: qsTr("Center, after the clock"), right: qsTr("Right"), tray: qsTr("Tray drawer")
    })
    readonly property int placedCount: order.reduce((n, s) => n + (sections[s] || []).length, 0)
    readonly property bool sideways: ["left", "right"].indexOf(backend.values["desktop.barPosition"]) >= 0
    function move(widget, from, to, index) { backend.act("bar.move", [widget.id, from, widget.index, to, index], ["bar"]) }
    function canStep(section, index, by) {
        const at = index + by
        return (at >= 0 && at < (sections[section] || []).length) || !!order[order.indexOf(section) + by]
    }
    // One place up or down, on into the next section past the end of this one.
    function step(widget, section, by) {
        const at = widget.index + by
        if (at >= 0 && at < (sections[section] || []).length) return move(widget, section, section, at)
        const next = order[order.indexOf(section) + by]
        if (next) move(widget, section, next, by < 0 ? (sections[next] || []).length : 0)
    }

    SettingsGroup {
        separated: true
        ToggleRow { setting: "desktop.barVisible"; label: qsTr("Show the bar") }
        ChoiceRow {
            setting: "desktop.barPosition"
            label: qsTr("Position on screen")
            options: [
                { value: "top", text: qsTr("Top") }, { value: "bottom", text: qsTr("Bottom") },
                { value: "left", text: qsTr("Left") }, { value: "right", text: qsTr("Right") }
            ]
        }
        ToggleRow {
            visible: (backend.lists.hardware || {}).laptop === true
            setting: "bar.batteryPercentage"
            label: qsTr("Show battery percentage")
        }
        SettingRow {
            visible: page.bars.length > 1
            label: qsTr("Active bar")
            sublabel: qsTr("Switch between Anarchy's built-in bar and custom bar plugins")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: page.bars
                textRole: "name"
                valueRole: "id"
                enabled: !page.working
                currentIndex: Math.max(0, page.bars.findIndex(b => b.id === page.activeBar))
                onActivated: {
                    if (currentValue === "anarchy.bar")
                        backend.act("bar.resetBar", [], ["bar", "plugins"])
                    else if (currentValue)
                        backend.act("bar.use", [currentValue], ["bar", "plugins"])
                }
                Accessible.name: qsTr("Active bar")
            }
        }
    }

    SettingsGroup {
        title: qsTr("Size and Background")
        ChoiceRow {
            setting: "appearance.barBackground"
            label: qsTr("Bar background")
            options: [
                { value: "auto", text: qsTr("Automatic") },
                { value: "glassy", text: qsTr("Glassy") },
                { value: "opaque", text: qsTr("Opaque") },
                { value: "none", text: qsTr("Clear") }
            ]
        }
        SliderRow {
            visible: backend.values["appearance.barBackground"] !== "none"
            setting: "bar.backgroundAlpha"
            label: qsTr("Bar background opacity")
            from: 0.2
            to: 1
            stepSize: 0.05
            format: v => qsTr("%1%").arg(Math.round(v * 100).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            visible: !page.sideways
            setting: "bar.height"
            label: qsTr("Bar height")
            from: 18
            to: 48
            format: v => qsTr("%1 px").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        SliderRow {
            visible: page.sideways
            setting: "bar.sideWidth"
            label: qsTr("Bar width on the side of the screen")
            from: 18
            to: 56
            format: v => qsTr("%1 px").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
        ToggleRow {
            setting: "bar.scaleWithFont"
            label: qsTr("Bar grows with the text size")
            sublabel: qsTr("The size above is for the standard text size, and follows Fonts › Text size")
        }
    }

    SettingsGroup {
        title: qsTr("Widgets")
        footer: page.available.length === 0 ? qsTr("Every widget is on the bar already. Plugins adds more.")
                                            : qsTr("Removing a widget turns its plugin off; adding it turns it back on.")
        // A small picture of the bar as it is laid out now.
        Rectangle {
            width: parent.width
            implicitHeight: preview.implicitHeight + ui.s(12)
            radius: theme.radius
            color: ui.normalFill
            border.width: 1
            border.color: ui.normalBorder

            RowLayout {
                id: preview
                anchors.fill: parent
                anchors.margins: ui.s(6)
                spacing: ui.s(6)
                component Chips: Flow {
                    property var names: []
                    spacing: ui.s(4)
                    Repeater {
                        model: parent.names
                        delegate: Rectangle {
                            required property string modelData
                            width: chip.implicitWidth + ui.s(8)
                            height: chip.implicitHeight + ui.s(4)
                            radius: theme.radius
                            color: ui.hoverFill
                            Text {
                                id: chip
                                anchors.centerIn: parent
                                text: parent.modelData
                                color: ui.fg
                                font.family: ui.font
                                font.pixelSize: ui.caption
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
                Chips { Layout.fillWidth: true; Layout.preferredWidth: 1; names: (page.sections.left || []).map(w => w.name) }
                Chips {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    names: ["centerBegin", "center", "centerEnd"].reduce((all, s) => all.concat((page.sections[s] || []).map(w => w.name)), [])
                }
                Chips {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    names: (page.sections.right || []).map(w => w.name)
                }
            }
        }
        SettingRow {
            visible: page.available.length > 0
            label: qsTr("Add a widget")
            ChoiceBox {
                id: widget
                maxWidth: Math.round(220 * ui.scale)
                model: page.available
                textRole: "name"
                valueRole: "id"
                currentIndex: -1
                placeholder: qsTr("Choose a widget")
                onCountChanged: Qt.callLater(() => currentIndex = -1)
                Accessible.name: qsTr("Widget to add")
            }
            ChoiceBox {
                id: where
                maxWidth: Math.round(220 * ui.scale)
                model: page.order.map(s => ({ value: s, text: page.sectionNames[s] }))
                textRole: "text"
                valueRole: "value"
                currentIndex: page.order.indexOf("right")
                Accessible.name: qsTr("Section")
            }
            DenButton {
                text: qsTr("Add")
                enabled: widget.currentIndex >= 0 && !page.working
                anchors.verticalCenter: parent.verticalCenter
                onClicked: backend.act("bar.add", [widget.currentValue, where.currentValue], ["bar", "plugins"])
            }
        }
        ButtonRow {
            label: qsTr("Restore default bar layout")
            sublabel: qsTr("Puts Anarchy's default widgets back on the bar")
            text: qsTr("Restore Defaults")
            enabled: !page.working
            onClicked: backend.act("bar.defaults", [], ["bar", "plugins"])
        }
    }

    // The arrows carry a widget on into the next section, so an empty one only
    // has to show once something is in it.
    Repeater {
        model: page.order
        delegate: SettingsGroup {
            id: group
            required property string modelData
            readonly property var widgets: page.sections[modelData] || []
            Layout.fillWidth: true
            visible: widgets.length > 0
            title: page.sectionNames[modelData]
            footer: modelData === "tray" ? qsTr("Widgets here open from the tray's drawer instead of sitting on the bar.")
                  : modelData === "center" ? qsTr("Put widgets beside the clock in the sections before and after it, or the clock moves off center.") : ""

            Repeater {
                model: group.widgets
                delegate: NavRow {
                    id: wrow
                    required property var modelData
                    label: modelData.name
                    sublabel: modelData.description || modelData.id
                    onOpen: win.openSub("BarWidget", modelData.name,
                                        { id: modelData.id, section: group.modelData, index: modelData.index })
                    DenButton {
                        glyph: "\u{F0143}"
                        bordered: false
                        enabled: !page.working && page.canStep(group.modelData, wrow.modelData.index, -1)
                        tooltip: qsTr("Move up")
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: page.step(wrow.modelData, group.modelData, -1)
                    }
                    DenButton {
                        glyph: "\u{F0140}"
                        bordered: false
                        enabled: !page.working && page.canStep(group.modelData, wrow.modelData.index, 1)
                        tooltip: qsTr("Move down")
                        anchors.verticalCenter: parent.verticalCenter
                        onClicked: page.step(wrow.modelData, group.modelData, 1)
                    }
                }
            }
        }
    }
}
