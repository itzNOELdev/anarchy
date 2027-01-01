import QtQuick
import qs.Commons
import qs.Commons as Commons

// One key, standing up from the screen until it is pressed.
Item {
  id: root

  // XKB's name for it, or a modifier's.
  required property string name
  property bool pressed: false
  property real size: Style.space(68)

  readonly property var icons: ({ Super: "󲀀", Shift: "󰘶", Return: "󰌑", Tab: "󰌒", BackSpace: "󰁮", space: "󱁐" })
  // The keys that are known by something else than XKB calls them.
  readonly property var labels: ({
    Left: "←", Right: "→", Up: "↑", Down: "↓", Escape: "Esc", BackSpace: "Backspace", Prior: "Page Up", Next: "Page Down", Print: "Print Screen",
    minus: "-", equal: "=", comma: ",", period: ".", slash: "/", backslash: "\\", semicolon: ";", apostrophe: "'", grave: "`",
    bracketleft: "[", bracketright: "]", less: "<", plus: "+", numbersign: "#", colon: ":", exclam: "!", dollar: "$", asterisk: "*", parenright: ")",
    ae: "Æ", oslash: "Ø", aring: "Å", adiaeresis: "Ä", odiaeresis: "Ö", udiaeresis: "Ü", ssharp: "ß",
    eacute: "É", egrave: "È", agrave: "À", ugrave: "Ù", ccedilla: "Ç", ntilde: "Ñ"
  })
  readonly property string label: labels[name] || name.charAt(0).toUpperCase() + name.slice(1)
  readonly property string icon: icons[name] || ""
  readonly property bool worded: label.length > 1

  // Color.popups exposes these two colors through a QtObject property.
  // qmllint disable missing-property
  readonly property color face: Qt.alpha(Commons.Color.popups.background, 1)
  readonly property color ink: Commons.Color.popups.text
  // qmllint enable missing-property
  readonly property color edge: Util.mix(face, ink, 0.25)
  readonly property real depth: Math.max(2, Math.round(size * 0.1))
  readonly property real corner: Math.round(size * 0.18)
  readonly property int line: Math.max(1, Style.space(1))

  implicitWidth: worded ? Math.max(size, words.implicitWidth + size * 0.44) : size
  implicitHeight: size + depth

  Rectangle {
    y: root.depth
    width: parent.width
    height: root.size
    radius: root.corner
    color: Util.mix(root.face, Qt.rgba(0, 0, 0, 1), 0.5)
    border { color: root.edge; width: root.line }
  }

  Rectangle {
    y: root.pressed ? Math.round(root.depth * 0.8) : 0
    width: parent.width
    height: root.size
    radius: root.corner
    color: root.face
    border { color: root.pressed ? Commons.Color.accent : root.edge; width: root.line }

    Behavior on y { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    Behavior on border.color { ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

    Text {
      visible: root.icon !== ""
      anchors { top: parent.top; right: parent.right; margins: Math.round(root.size * 0.14) }
      text: root.icon
      textFormat: Text.PlainText
      color: root.ink
      font.family: root.name === "Super" ? "reynard" : Commons.Style.fontFamily
      font.pixelSize: Math.round(root.size * 0.28)
    }

    Text {
      id: words
      x: root.icon !== "" ? Math.round(root.size * 0.18) : Math.round((parent.width - width) / 2)
      y: Math.round(root.icon !== "" ? parent.height - height - root.size * 0.12 : (parent.height - height) / 2)
      text: root.label
      textFormat: Text.PlainText
      color: root.ink
      font.family: Commons.Style.fontFamily
      font.pixelSize: Math.round(root.size * (root.worded ? 0.25 : 0.42))
      font.bold: true
    }
  }
}
