import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Trail

// One block of the page: a heading, a paragraph, a table. The space above it
// is part of it, so a jump to a heading leaves room over the words.
Item {
    id: root

    required property var block
    required property var window
    readonly property string anchor: block.anchor ?? ""
    readonly property int size: window.textSize
    readonly property string previous: block.after
    readonly property int above: previous === "" ? 0
        : block.type === "heading" ? Math.round(size * (block.level <= 2 ? 2.4 : 1.8))
        : block.type === "item" && previous === "item" ? Math.round(size * 0.45)
        : previous === "heading" ? Math.round(size * 0.8) : Math.round(size * 1.1)

    implicitHeight: above + content.implicitHeight

    Loader {
        id: content
        y: root.above
        width: root.width
        sourceComponent: ({ heading: heading, text: words, item: words, quote: words, code: code, image: picture,
                            table: table, rule: rule })[root.block.type]
    }

    Component {
        id: heading
        Label {
            text: root.window.styled(root.block.html)
            textFormat: Text.StyledText
            wrapMode: Text.Wrap
            font.pixelSize: Math.round(root.size * [2, 1.5, 1.2, 1][Math.min(root.block.level, 4) - 1])
            font.bold: true
            onLinkActivated: link => backend.follow(link)
        }
    }

    Component {
        id: words
        Item {
            readonly property int indent: root.block.type === "item" ? root.size * (1.8 + 1.6 * root.block.depth)
                                        : root.block.type === "quote" ? root.size * 1.2 : 0
            implicitHeight: text.implicitHeight

            Rectangle {
                visible: root.block.type === "quote"
                width: 3
                height: parent.height
                color: theme.accent
            }
            Text {
                visible: root.block.type === "item"
                x: parent.indent - width - root.size * 0.6
                text: root.block.marker || "•"
                font.family: theme.fontFamily
                font.pixelSize: root.size
                lineHeight: 1.45
                color: theme.accent
            }
            // A TextEdit rather than a Text, so the words can be selected.
            TextEdit {
                id: text
                objectName: "words"
                x: parent.indent
                width: parent.width - x
                text: "<p style=\"line-height:145%\">" + root.window.styled(root.block.html ?? "") + "</p>"
                textFormat: TextEdit.RichText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: theme.foreground
                selectionColor: theme.accent
                selectedTextColor: theme.accentForeground
                font.family: theme.fontFamily
                font.pixelSize: root.size
                onLinkActivated: link => backend.follow(link)
                HoverHandler { cursorShape: text.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor }
            }
        }
    }

    Component {
        id: code
        Rectangle {
            implicitHeight: Math.max(lines.implicitHeight + 28, copy.height + 16)
            color: root.window.faint
            border.color: root.window.line
            radius: theme.radius

            // Long lines wrap beside the button: nothing is cut off, and the
            // button copies them whole.
            TextEdit {
                id: lines
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: copy.x - x - 10
                text: root.block.code
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                color: theme.foreground
                selectionColor: theme.accent
                selectedTextColor: theme.accentForeground
                font.family: theme.fontFamily
                font.pixelSize: root.size
                HoverHandler { cursorShape: Qt.IBeamCursor }
            }
            AbstractButton {
                id: copy
                objectName: "copy"
                property bool done: false
                anchors.right: parent.right
                anchors.rightMargin: 8
                y: lines.lineCount > 1 ? 8 : (parent.height - height) / 2
                // The wider of its two words, so it doesn't jump when pressed.
                width: Math.ceil(widest.advanceWidth) + 20
                height: Math.round(theme.textSize * 2.1)
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                text: done ? qsTr("Copied") : qsTr("Copy")
                onClicked: {
                    backend.copy(root.block.code)
                    done = true
                    again.restart()
                }
                background: Rectangle {
                    radius: theme.radius
                    color: copy.hovered ? root.window.line : root.window.faint
                }
                contentItem: Label {
                    text: copy.text
                    font.pixelSize: theme.textSize
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: copy.done ? theme.accent : copy.hovered ? theme.foreground : root.window.quiet
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                Timer { id: again; interval: 1500; onTriggered: copy.done = false }
                TextMetrics {
                    id: widest
                    font.family: theme.fontFamily
                    font.pixelSize: theme.textSize
                    text: qsTr("Copied")
                }
            }
        }
    }

    Component {
        id: picture
        Item {
            readonly property size natural: root.block.size
            readonly property real shown: Math.min(width, natural.width)
            implicitHeight: natural.width > 0 ? Math.round(shown * natural.height / natural.width) : missing.implicitHeight

            Loader {
                width: parent.shown
                height: parent.height
                sourceComponent: root.block.animated ? moving : still
            }
            Component {
                id: still
                Image {
                    source: pictures.base + root.block.source
                    asynchronous: true
                    mipmap: true
                    // The old colors stay until the new ones are ready.
                    retainWhileLoading: true
                    Accessible.role: Accessible.Graphic
                    Accessible.name: root.block.alt
                }
            }
            Component {
                id: moving
                MovingPicture {
                    provider: pictures
                    source: root.block.source
                    Accessible.role: Accessible.Graphic
                    Accessible.name: root.block.alt
                }
            }
            Label {
                id: missing
                visible: parent.natural.width <= 0
                width: parent.width
                text: root.block.alt
                wrapMode: Text.Wrap
                font.italic: true
                color: root.window.quiet
            }
        }
    }

    Component {
        id: table
        PageTable {
            block: root.block
            window: root.window
        }
    }

    Component {
        id: rule
        Rectangle { implicitHeight: 1; color: root.window.line }
    }
}
