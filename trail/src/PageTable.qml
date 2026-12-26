import QtQuick

// A table that always fits the page: a column gets the width its longest cell
// needs when there is room, and otherwise its share of what there is.
Column {
    id: root

    required property var block
    required property var window
    readonly property int pad: 10
    readonly property var widths: share(width)

    function share(total) {
        const longest = block.longest.map(n => n * letter.advanceWidth + 2 * pad + 2)
        const word = block.word.map((n, i) => Math.min(n, 28) * letter.advanceWidth + 2 * pad + 2)
        const sum = list => list.reduce((a, b) => a + b, 0)
        if (sum(longest) <= total) {
            // The last column takes what is left, so the lines reach the edge.
            longest[longest.length - 1] += total - sum(longest)
            return longest
        }
        if (sum(word) >= total)
            return word.map(w => w * total / sum(word))
        const spare = (total - sum(word)) / (sum(longest) - sum(word))
        return word.map((w, i) => w + (longest[i] - w) * spare)
    }

    TextMetrics {
        id: letter
        font.family: theme.fontFamily
        font.pixelSize: root.window.textSize - 1
        text: "m"
    }

    Repeater {
        model: [root.block.header].concat(root.block.rows)
        delegate: Rectangle {
            id: line
            required property var modelData
            required property int index
            width: root.width
            height: cells.implicitHeight + 1
            color: index === 0 ? root.window.faint : "transparent"

            Row {
                id: cells
                Repeater {
                    model: line.modelData
                    delegate: Text {
                        required property string modelData
                        required property int index
                        width: root.widths[index]
                        padding: root.pad
                        topPadding: 8
                        bottomPadding: 8
                        text: root.window.styled(modelData)
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        lineHeight: 1.2
                        color: theme.foreground
                        font.family: theme.fontFamily
                        font.pixelSize: root.window.textSize - 1
                        font.bold: line.index === 0
                        onLinkActivated: link => backend.follow(link)
                        HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.window.line }
        }
    }
}
