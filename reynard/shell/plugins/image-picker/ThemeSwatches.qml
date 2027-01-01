pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// Under the theme picker's preview: a few app icons at the left and the palette
// at the right, in the highlighted theme's own colors. reynard-theme-swatches
// draws them ahead for every theme, so stepping through themes only swaps
// pictures that are ready.
Item {
  id: root

  // One half of a theme, such as catppuccin.dark.
  property string theme: ""
  property var index: ({})

  readonly property var palette: (index.themes || {})[theme] || []
  readonly property var icons: palette.length > 0 ? index.icons || [] : []
  // The order reynard-theme-swatches writes them in.
  readonly property color background: colorAt(0, Commons.Color.background)
  readonly property color outline: colorAt(3, Commons.Color.muted)
  readonly property color foreground: colorAt(4, Commons.Color.foreground)
  readonly property color accent: colorAt(5, Commons.Color.accent)

  implicitHeight: 68

  function colorAt(position, fallback) {
    var value = String(palette[position] || "")
    return /^#[0-9A-Fa-f]{6}$/.test(value) ? value : fallback
  }

  function refresh() {
    if (!drawing.running) drawing.running = true
  }

  Process {
    id: drawing
    command: ["reynard-theme-swatches"]
    onExited: drawn.reload()
  }

  FileView {
    id: drawn
    path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/reynard/theme-selector/swatches/index.json"
    printErrors: false
    onLoaded: {
      try { root.index = JSON.parse(text()) } catch (e) { root.index = {} }
    }
  }

  component Block: Rectangle {
    height: root.height
    color: root.background
    border.color: root.outline
    border.width: 1
    radius: Math.min(Style.cornerRadius, 12)
  }

  Block {
    visible: root.icons.length > 0
    width: iconRow.width + 24

    Row {
      id: iconRow
      anchors.centerIn: parent
      spacing: 4

      Repeater {
        model: root.icons

        Image {
          required property string modelData
          width: 42
          height: 42
          source: Util.fileUrl(root.index.dir + "/" + root.theme + "/" + modelData)
          sourceSize.width: Math.ceil(42 * Screen.devicePixelRatio)
          sourceSize.height: Math.ceil(42 * Screen.devicePixelRatio)
          asynchronous: true
          retainWhileLoading: true
        }
      }
    }
  }

  Block {
    visible: root.palette.length > 0
    anchors.right: parent.right
    width: swatches.width + 24

    Grid {
      id: swatches
      anchors.centerIn: parent
      columns: 7
      spacing: 4

      Repeater {
        model: root.palette.length

        Rectangle {
          required property int index
          width: 28
          height: 22
          color: root.colorAt(index, "transparent")
          border.color: root.outline
          border.width: 1
          radius: Math.min(Style.cornerRadius / 3, 5)
        }
      }
    }
  }
}
