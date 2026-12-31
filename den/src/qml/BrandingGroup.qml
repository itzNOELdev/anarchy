import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

// The logo Reynard shows on the screensaver or the About screen, a picture or
// the user's own text, with the ways to change it.
SettingsGroup {
    id: group
    property string which: "screensaver"
    readonly property string art: (backend.lists.branding || {})[which] || ""
    readonly property string picture: (backend.lists.branding || {})[which + "Picture"] || ""

    Rectangle {
        width: parent.width
        implicitHeight: (group.picture ? ui.s(140) : Math.min(artText.implicitHeight, ui.s(220))) + ui.s(24)
        radius: theme.radius
        color: ui.normalFill
        border.width: 1
        border.color: ui.normalBorder
        clip: true
        Image {
            id: artPicture
            anchors.fill: parent
            anchors.margins: ui.s(20)
            source: group.picture
            sourceSize: Qt.size(ui.s(640), ui.s(200))
            fillMode: Image.PreserveAspectFit
            visible: false
        }
        // The shape in the accent. Reynard's own is black and needs lifting to
        // white first; the user's is kept white, and has its time in the address.
        MultiEffect {
            anchors.fill: artPicture
            source: artPicture
            visible: group.picture !== ""
            brightness: group.picture.includes("?") ? 0 : 1
            colorization: 1
            colorizationColor: ui.accent
        }
        // Art taller than the box scrolls inside it rather than losing its
        // top and bottom.
        Flickable {
            id: artView
            visible: group.picture === ""
            anchors.fill: parent
            anchors.margins: ui.s(12)
            contentWidth: width
            contentHeight: Math.max(height, artText.implicitHeight)
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: DenScrollBar {}
            Text {
                id: artText
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.max(0, (artView.height - implicitHeight) / 2)
                text: group.art
                color: ui.accent
                font.family: ui.iconFont
                // Small enough that the widest line fits.
                font.pixelSize: Math.max(5, Math.min(ui.small, Math.floor(artView.width / Math.max(1, group.longest) / 0.6)))
                lineHeight: 1.0
                textFormat: Text.PlainText
            }
        }
    }
    readonly property int longest: art.split("\n").reduce((n, l) => Math.max(n, l.length), 0)

    SettingRow {
        label: ""
        DenButton {
            text: qsTr("Edit Text")
            onClicked: backend.act("branding.edit", [group.which])
        }
        DenButton {
            text: qsTr("From a Picture")
            onClicked: backend.act("branding.image", [group.which])
        }
        DenButton {
            text: qsTr("Restore Reynard's")
            bordered: false
            onClicked: backend.act("branding.reset", [group.which], ["branding"])
        }
    }
}
