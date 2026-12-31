import QtQuick

// Somebody's picture, or the first letter of their name without one, as the
// login screen draws them.
Rectangle {
    id: frame
    property string picture
    property string name
    property int size: ui.s(32)

    width: size
    height: size
    radius: Math.min(theme.radius, size / 2)
    color: ui.hoverFill
    border.width: photo.visible ? 0 : 1
    border.color: ui.normalBorder
    Text {
        anchors.centerIn: parent
        visible: !photo.visible
        text: frame.name.slice(0, 1).toUpperCase()
        color: ui.accent
        font.family: ui.font
        font.pixelSize: Math.round(frame.size * 0.45)
        font.bold: true
        textFormat: Text.PlainText
    }
    Image {
        id: photo
        anchors.fill: parent
        visible: status === Image.Ready
        source: frame.picture
        sourceSize: Qt.size(128, 128)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
    }
}
