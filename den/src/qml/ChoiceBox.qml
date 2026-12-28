import QtQuick
import QtQuick.Controls
import Den 1.0

// The shell's dropdown (qs.Ui Dropdown): an outlined box with the current
// choice and a chevron, opening a list with the popup border.
ComboBox {
    id: box
    property int maxWidth: Math.round(260 * ui.scale)
    property string placeholder

    width: Math.min(Math.max(metrics.advanceWidth + current.glyphRoom + leftPadding + rightPadding, ui.s(90)), maxWidth)
    implicitHeight: ui.controlHeight
    // The same room on both sides, so the chevron never covers the text
    // whichever side it sits on in the reading direction.
    leftPadding: ui.s(18) + arrow.implicitWidth
    rightPadding: ui.s(18) + arrow.implicitWidth
    font.family: ui.font
    font.pixelSize: ui.body
    displayText: currentIndex < 0 && placeholder.length > 0 ? placeholder : currentText

    function glyphOf(entry) { return entry && entry.glyph ? entry.glyph : "" }
    function familyOf(entry) { return entry && entry.glyphFamily ? entry.glyphFamily : ui.iconFont }

    // A choice as the box and its list show it: its glyph, if it has one, then
    // its text.
    component Choice: Item {
        property string glyph
        property string glyphFamily: ui.iconFont
        property alias text: label.text
        property alias color: label.color
        readonly property real glyphRoom: glyph.length > 0 ? picture.width + ui.s(6) : 0
        implicitHeight: label.implicitHeight

        Text {
            id: picture
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            // One width for every glyph, so the texts line up.
            width: ui.s(16)
            horizontalAlignment: Text.AlignHCenter
            visible: parent.glyph.length > 0
            text: parent.glyph
            color: label.color
            font.family: parent.glyphFamily
            font.pixelSize: ui.body
            textFormat: Text.PlainText
        }
        Text {
            id: label
            anchors.fill: parent
            anchors.leftMargin: parent.glyphRoom
            font: box.font
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            textFormat: Text.PlainText
        }
    }

    TextMetrics {
        id: metrics
        font: box.font
        text: box.displayText
    }

    contentItem: Choice {
        id: current
        glyph: box.currentIndex >= 0 && box.model ? box.glyphOf(box.model[box.currentIndex]) : ""
        glyphFamily: box.familyOf(box.currentIndex >= 0 && box.model ? box.model[box.currentIndex] : null)
        text: box.displayText
        color: box.currentIndex < 0 ? ui.muted : ui.fg
    }

    indicator: Text {
        id: arrow
        x: box.width - width - ui.s(10)
        anchors.verticalCenter: parent.verticalCenter
        text: box.popup.visible ? "\u{F0143}" : "\u{F0140}"
        color: Qt.darker(ui.fg, 1.2)
        font.family: ui.iconFont
        font.pixelSize: ui.body
        textFormat: Text.PlainText
    }

    background: Rectangle {
        radius: theme.radius
        color: box.pressed ? ui.pressedFill : box.hovered || box.visualFocus ? ui.hoverFill : ui.normalFill
        border.width: 1
        border.color: box.visualFocus ? ui.accent : box.hovered ? ui.alpha(ui.fg, 0.55) : ui.normalBorder
    }

    delegate: ItemDelegate {
        id: option
        required property var modelData
        required property int index
        width: ListView.view ? ListView.view.width : box.width
        height: ui.controlHeight
        highlighted: box.highlightedIndex === index || (ListView.view && ListView.view.found === index)
        contentItem: Choice {
            glyph: box.glyphOf(option.modelData)
            glyphFamily: box.familyOf(option.modelData)
            text: option.modelData[box.textRole] !== undefined ? option.modelData[box.textRole] : option.modelData
            color: option.index === box.currentIndex ? ui.accent : ui.fg
        }
        background: Rectangle {
            color: option.highlighted ? ui.hoverFill : "transparent"
        }
    }

    // Long lists (time zones) get a field to type into: the list jumps to
    // the first choice that matches, and Enter picks it.
    readonly property bool filterable: count > 30
    function matchFrom(text) {
        const needle = text.trim()
        if (needle.length === 0) return -1
        const first = find(needle, Qt.MatchStartsWith)
        return first >= 0 ? first : find(needle, Qt.MatchContains)
    }

    // The box keeps the keyboard while its menu is open, so Escape is claimed
    // here before the window's shortcut takes it.
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape && menu.visible) event.accepted = true }

    popup: Popup {
        id: menu
        // Grows from the box's far edge back toward the page, since boxes
        // sit at the end of their rows, and stays inside the window.
        x: box.width - width
        y: box.height + ui.s(2)
        margins: ui.s(8)
        width: Math.max(box.width, Math.min(box.maxWidth + ui.s(60), Math.round(380 * ui.scale)))
        implicitHeight: menuColumn.implicitHeight + 2
        padding: 1
        transformOrigin: Popup.Top
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: ui.duration(ui.openDuration); easing.type: Easing.OutQuint }
            NumberAnimation { property: "scale"; from: ui.closedScale; to: 1; duration: ui.duration(ui.openDuration); easing.type: Easing.OutQuint }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: ui.duration(ui.closeDuration); easing.type: Easing.OutQuint }
            NumberAnimation { property: "scale"; to: ui.closedScale; duration: ui.duration(ui.closeDuration); easing.type: Easing.OutQuint }
        }
        // Opens at the current choice, not at the top of a long list, and takes
        // the keyboard before the fade is over.
        onAboutToShow: {
            filter.text = ""
            Qt.callLater(function() {
                if (box.currentIndex >= 0) list.positionViewAtIndex(box.currentIndex, ListView.Center)
                if (box.filterable) filter.forceActiveFocus()
            })
        }
        onAboutToHide: if (box.filterable) Qt.callLater(function() { box.forceActiveFocus() })
        contentItem: Column {
            id: menuColumn
            DenField {
                id: filter
                visible: box.filterable
                width: parent.width
                placeholderText: qsTr("Type to find")
                onTextChanged: {
                    const i = box.matchFrom(text)
                    list.found = i
                    if (i >= 0) list.positionViewAtIndex(i, ListView.Beginning)
                }
                Keys.onReturnPressed: {
                    const i = list.found >= 0 ? list.found : box.highlightedIndex
                    if (i < 0) return
                    box.currentIndex = i
                    box.activated(i)
                    menu.close()
                }
                Keys.onDownPressed: if (list.found < box.count - 1) { list.found++; list.positionViewAtIndex(list.found, ListView.Contain) }
                Keys.onUpPressed: if (list.found > 0) { list.found--; list.positionViewAtIndex(list.found, ListView.Contain) }
                Accessible.name: qsTr("Type to find")
            }
            ListView {
                id: list
                property int found: -1
                width: parent.width
                height: Math.min(contentHeight, ui.controlHeight * 10)
                clip: true
                model: box.delegateModel
                currentIndex: box.highlightedIndex
                highlightMoveDuration: 0
                boundsBehavior: Flickable.StopAtBounds
                Scroller { target: list; duration: ui.duration(140) }
                ScrollBar.vertical: DenScrollBar {}
            }
        }
        background: Rectangle {
            color: ui.bg
            border.color: ui.accent
            border.width: 1
            radius: theme.radius
        }
    }
}
