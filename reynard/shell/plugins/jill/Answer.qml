pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Answer.js" as Markdown

// What Jill says, laid out: paragraphs, lists, names side by side, tables and
// code.
Column {
  id: root

  property string text: ""
  property color foreground: Commons.Color.menu.text
  property string fontFamily: Style.font.menuFamily

  readonly property var blocks: Markdown.parse(text)
  readonly property color quiet: Util.alpha(foreground, 0.62)

  spacing: Style.space(10)

  Repeater {
    // The count, not the blocks: an answer arrives a word at a time, and only
    // its last block changes.
    model: root.blocks.length

    Loader {
      id: part
      required property int index
      readonly property var block: root.blocks[index] || ({ kind: "text", text: "" })
      width: root.width
      sourceComponent: ({ list: list, names: names, table: table, code: code, title: title })[block.kind] || paragraph

      Component {
        id: paragraph
        Words {
          raw: part.block.text || ""
          // A short answer on its own is the headline.
          font.pixelSize: root.blocks.length === 1 && raw.length < 160 ? Style.font.heading : Style.font.title
        }
      }

      Component {
        id: title
        Text {
          textFormat: Text.PlainText
          text: part.block.text || ""
          wrapMode: Text.Wrap
          color: Commons.Color.accent
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
          font.bold: true
        }
      }

      Component {
        id: list
        Column {
          id: rows
          readonly property var items: part.block.items || []
          spacing: Style.space(5)
          Repeater {
            model: rows.items.length
            Row {
              required property int index
              readonly property var item: rows.items[index] || ({ mark: "", text: "", deep: false })
              x: item.deep ? Style.space(18) : 0
              width: rows.width - x
              spacing: Style.space(8)
              Text {
                id: mark
                textFormat: Text.PlainText
                text: parent.item.mark
                color: Commons.Color.accent
                lineHeight: 1.15
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
              }
              Words {
                width: parent.width - mark.width - parent.spacing
                raw: parent.item.text
              }
            }
          }
        }
      }

      Component {
        id: names
        Grid {
          id: grid
          readonly property var items: part.block.items || []
          readonly property real widest: metrics.advanceWidth * Math.max(1, ...items.map(name => name.length))
          columns: Math.max(1, Math.floor((width + columnSpacing) / (widest + columnSpacing)))
          columnSpacing: Style.space(14)
          rowSpacing: Style.space(5)
          TextMetrics {
            id: metrics
            text: "0"
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
          }
          Repeater {
            model: grid.items
            Text {
              required property string modelData
              width: (grid.width - grid.columnSpacing * (grid.columns - 1)) / grid.columns
              textFormat: Text.PlainText
              text: modelData
              elide: Text.ElideRight
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
            }
          }
        }
      }

      Component {
        id: table
        GridLayout {
          id: sheet
          readonly property var cells: part.block.cells || []
          columns: part.block.columns || 1
          columnSpacing: Style.space(16)
          rowSpacing: Style.space(6)
          Repeater {
            model: sheet.cells.length
            Words {
              required property int index
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignTop
              raw: sheet.cells[index] || ""
              color: index < sheet.columns ? root.quiet : root.foreground
              font.pixelSize: Style.font.subtitle
            }
          }
        }
      }

      Component {
        id: code
        Rectangle {
          implicitHeight: codeText.implicitHeight + Style.space(16)
          radius: Style.cornerRadius
          color: Util.alpha(root.foreground, 0.06)
          Text {
            id: codeText
            x: Style.space(10)
            y: Style.space(8)
            width: parent.width - Style.space(20)
            textFormat: Text.PlainText
            text: part.block.text || ""
            wrapMode: Text.WrapAnywhere
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
          }
        }
      }
    }
  }

  component Words: Text {
    property string raw: ""
    text: Markdown.inline(raw, String(Commons.Color.accent))
    textFormat: Text.StyledText
    wrapMode: Text.Wrap
    lineHeight: 1.15
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.title
  }
}
