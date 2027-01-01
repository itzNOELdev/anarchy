pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "ScaleModel.js" as Model

// The scales a display can be set to, as the shell's display panel and Hob show
// them (Ui/ScaleChooser.qml in Reynard's shell): a button for each one offered,
// three to a row, and Custom for the rest. What they are comes from
// reynard-hyprland-monitor-scales, and the same command applies one: it takes
// back a scale that is hard to use unless it is kept in time.
ColumnLayout {
    id: picker
    // An entry of the "monitors" list.
    property var display
    readonly property var scales: display ? display.scales : null
    readonly property var buttons: scales ? scales.buttons : []
    readonly property int count: buttons.length + 1
    readonly property real current: display ? display.scale : 0
    readonly property int currentIndex: {
        const index = Model.indexOf(buttons, current)
        return index >= 0 ? index : buttons.length
    }
    property bool customOpen: false
    readonly property var typed: Model.read(scales ? scales.all : [], field.text)
    // A scale waiting for an answer, then the one being tried.
    property real warned: 0
    property bool trying: false

    width: parent ? parent.width : 0
    spacing: ui.s(8)
    enabled: backend.busy.indexOf("monitor.scale") < 0
    readonly property string key: display ? display.key : ""
    onKeyChanged: customOpen = false

    function shown(scale) { return qsTr("%1x").arg(Model.rounded(scale).toLocaleString(Qt.locale(), 'f', -128)) }
    function room(scale) {
        const turned = display.transform % 2 === 1
        const w = Math.round((turned ? display.height : display.width) / scale)
        const h = Math.round((turned ? display.width : display.height) / scale)
        return qsTr("%1 × %2").arg(w).arg(h)
    }
    function choose(scale) {
        customOpen = false
        warned = scale
        if (Model.comfortable(scales, scale)) apply(false)
        else daring.open()
    }
    function apply(hard) {
        trying = hard
        backend.act("monitor.scale", [display.name, String(warned)], ["monitors"])
    }
    function press(index) {
        if (index < buttons.length) { choose(buttons[index]); return }
        customOpen = !customOpen
        if (!customOpen) return
        field.text = String(Model.rounded(current))
        field.forceActiveFocus()
        field.selectAll()
    }
    function step(direction) {
        const from = Model.parse(field.text)
        const near = Model.around(scales.all, isFinite(from) ? from : current)
        const next = direction > 0 ? near.above : near.below
        if (next) field.text = String(Model.rounded(next))
    }

    Connections {
        target: backend
        function onActionFinished(action, error) {
            if (action !== "monitor.scale" || !picker.trying) return
            picker.trying = false
            if (error.length === 0) keep.open()
        }
    }

    component Said: Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignLeft
        color: ui.muted
        font.family: ui.font
        font.pixelSize: ui.small
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
    }

    // What a scale leaves room for: the one under the pointer or the keyboard,
    // else the one in use.
    property int pointedIndex: -1
    readonly property string note: {
        if (!scales || !display) return ""
        if (pointedIndex < 0 || pointedIndex > buttons.length) return room(current)
        if (pointedIndex === buttons.length)
            return qsTr("%1 to %2").arg(shown(scales.all[0])).arg(shown(scales.all[scales.all.length - 1]))
        const size = room(buttons[pointedIndex])
        return Model.same(buttons[pointedIndex], scales.recommended) ? qsTr("Recommended") + " · " + size : size
    }

    Item {
        id: grid
        Layout.fillWidth: true
        readonly property real gap: ui.s(6)
        implicitHeight: Model.rows(picker.count) * (ui.controlHeight + gap) - gap

        Repeater {
            model: picker.count
            DenButton {
                id: tile
                required property int index
                readonly property bool custom: index === picker.buttons.length
                readonly property bool lit: picker.currentIndex === index
                readonly property bool recommended: !custom && Model.same(picker.buttons[index], picker.scales.recommended)
                readonly property var place: Model.cell(index, picker.count, grid.width, ui.controlHeight, grid.gap)
                x: place.x; y: place.y; width: place.w
                text: !custom ? picker.shown(picker.buttons[index])
                    : lit ? qsTr("Custom %1").arg(picker.shown(picker.current)) : qsTr("Custom")
                selected: lit || (custom && picker.customOpen)
                onHotChanged: {
                    if (hot) picker.pointedIndex = index
                    else if (picker.pointedIndex === index) picker.pointedIndex = -1
                }
                onClicked: picker.press(index)
                Accessible.name: recommended ? text + ", " + qsTr("Recommended") : text

                Rectangle {
                    visible: tile.recommended
                    anchors { top: parent.top; right: parent.right; margins: ui.s(6) }
                    width: ui.s(5); height: width; radius: width / 2
                    color: ui.accent
                }
            }
        }
    }

    Said {
        visible: !picker.customOpen
        text: picker.note
    }

    RowLayout {
        visible: picker.customOpen
        Layout.fillWidth: true
        spacing: ui.s(6)
        DenButton { text: "−"; Accessible.name: qsTr("Smaller"); onClicked: picker.step(-1) }
        DenField {
            id: field
            Layout.fillWidth: true
            horizontalAlignment: TextInput.AlignHCenter
            Accessible.name: qsTr("Scale")
            onAccepted: if (picker.typed.scale) picker.choose(picker.typed.scale)
            Keys.onEscapePressed: picker.customOpen = false
            Keys.onUpPressed: picker.step(1)
            Keys.onDownPressed: picker.step(-1)
        }
        DenButton { text: "+"; Accessible.name: qsTr("Larger"); onClicked: picker.step(1) }
        DenButton {
            text: qsTr("Apply")
            enabled: picker.typed.scale !== undefined
            onClicked: picker.choose(picker.typed.scale)
        }
    }
    Said {
        visible: picker.customOpen
        text: {
            const t = picker.typed
            if (t.scale) return qsTr("%1 leaves room for %2.").arg(picker.shown(t.scale)).arg(picker.room(t.scale))
            if (t.problem === "small") return qsTr("That's smaller than this screen goes. The smallest is:")
            if (t.problem === "large") return qsTr("That's larger than this screen goes. The largest is:")
            if (t.problem === "fit") return qsTr("%1 doesn't fit this screen's pixels evenly, so it would look blurry. These are the nearest that do:").arg(picker.shown(t.wanted))
            return qsTr("Type a number, such as 1.5 or 150%.")
        }
    }
    RowLayout {
        id: nearest
        readonly property var offers: [picker.typed.below, picker.typed.above].filter(s => s > 0)
        visible: picker.customOpen && offers.length > 0
        Layout.fillWidth: true
        spacing: ui.s(6)
        Repeater {
            model: nearest.offers
            DenButton {
                required property real modelData
                Layout.fillWidth: true
                text: picker.shown(modelData)
                onClicked: picker.choose(modelData)
            }
        }
    }

    DenDialog {
        id: daring
        title: qsTr("Feeling like a daredevil?")
        acceptText: qsTr("Use it anyway")
        rejectText: qsTr("Go back")
        onAccepted: picker.apply(true)
        Said {
            text: picker.warned > 1
                ? qsTr("At %1 there is only room for %2, so windows and buttons won't all fit. You really shouldn't. If you do, it goes back by itself unless you keep it.").arg(picker.shown(picker.warned)).arg(picker.warned > 0 ? picker.room(picker.warned) : "")
                : qsTr("At %1 everything is half the size it should be, or less. You really shouldn't, unless you have a magnifying glass. If you do, it goes back by itself unless you keep it.").arg(picker.shown(picker.warned))
        }
    }

    // The command's own timer puts the scale back, so this only has to say so.
    DenDialog {
        id: keep
        title: qsTr("Can you still read this?")
        acceptText: qsTr("Keep it")
        rejectText: qsTr("Undo")
        closePolicy: Popup.NoAutoClose
        property double until: 0
        property int remaining: 15
        onAboutToShow: { until = Date.now() + 14000; remaining = 14; countdown.start() }
        onAboutToHide: countdown.stop()
        onAccepted: backend.act("monitor.scale.keep", [], ["monitors"])
        onRejected: backend.act("monitor.scale.undo", [], ["monitors"])
        Timer {
            id: countdown
            interval: 250
            repeat: true
            onTriggered: {
                keep.remaining = Math.max(0, Math.ceil((keep.until - Date.now()) / 1000))
                if (Date.now() < keep.until + 1500) return
                keep.close()
                backend.load("monitors")
            }
        }
        Said { text: qsTr("It goes back in %n seconds.", "", keep.remaining) }
    }
}
