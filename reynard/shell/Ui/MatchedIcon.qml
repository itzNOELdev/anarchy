pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

// An app's icon: as it is, or with `matched` drawn in the theme's colors as a
// Papercraft icon would be. The effect is drawn once into a texture of `side`
// pixels, so scaling or moving it costs what an image does, and it is drawn
// again only when the theme changes.
Item {
  id: root

  property string source: ""
  property bool matched: false
  // services/IconMatch
  property var matcher: null
  // Pixels a side to decode at.
  property int side: 64
  property bool asynchronous: true
  property bool mipmap: false

  readonly property bool matching: matched && !!matcher && matcher.active && source !== ""
    && GraphicsInfo.api !== GraphicsInfo.Software && !(studied && !look)
  property var look: null
  // The last look there was, for the effect to draw until it is taken down, and
  // the tones it fades from when the theme changes.
  property var shown: null
  property var past: null
  readonly property int fadeTime: Style.duration(250)
  property string drawnSource: ""
  property bool studied: false
  readonly property bool drawn: !!effect.item && effect.item.status === Image.Ready
  readonly property int status: !matching ? plain.status : effect.item ? effect.item.status : Image.Loading
  // An icon already on screen stays as it is until its match has been drawn.
  property bool holding: false
  onMatchingChanged: holding = matching && plain.status === Image.Ready

  function update() {
    var known = !!matcher && source !== "" && matcher.known(source)
    // In this order, so a studied icon is never taken for one with no match.
    var next = known && matched ? matcher.look(source) : null
    if (next) {
      past = fadeTime > 0 && look && visible && drawnSource === source ? shown.tones : null
      drawnSource = source
      shown = next
    }
    look = next
    studied = known
  }

  onSourceChanged: {
    holding = false
    update()
  }
  onMatchedChanged: update()
  onMatcherChanged: update()
  Component.onCompleted: update()

  Connections {
    target: root.matched ? root.matcher : null
    function onThemeChanged() { root.update() }
    function onStudied(source) { if (source === root.source) root.update() }
  }

  Image {
    id: plain
    anchors.fill: parent
    source: root.matching && !(root.holding && !root.drawn) ? "" : root.source
    sourceSize: Qt.size(root.side, root.side)
    fillMode: Image.PreserveAspectFit
    asynchronous: root.asynchronous
    smooth: true
    mipmap: root.mipmap
  }

  Loader {
    active: root.matching && !root.studied
    sourceComponent: IconReader {
      matcher: root.matcher
      source: root.source
    }
  }

  Loader {
    id: effect
    anchors.fill: parent
    active: root.matching && !!root.look

    sourceComponent: Item {
      readonly property int status: shader.status === ShaderEffect.Error ? Image.Error : icon.status

      Image {
        id: icon
        // The shader reads a square of this many pixels.
        readonly property int pixels: 128
        visible: false
        width: pixels
        height: pixels
        source: root.source
        sourceSize: Qt.size(pixels, pixels)
        fillMode: Image.PreserveAspectFit
        asynchronous: root.asynchronous
        layer.enabled: implicitWidth !== pixels || implicitHeight !== pixels
        layer.textureSize: Qt.size(pixels, pixels)
        layer.smooth: true
      }

      ShaderEffect {
        id: shader

        readonly property var look: root.shown
        property real fade: 0

        function tone(i) {
          var to = look.tones[i]
          return root.past ? root.past[i].plus(to.minus(root.past[i]).times(fade)) : to
        }

        Connections {
          target: root
          function onPastChanged() { if (root.past) fading.restart() }
        }
        // The bar changes color over the same 250 ms.
        NumberAnimation {
          id: fading
          target: shader
          property: "fade"
          from: 0
          to: 1
          duration: root.fadeTime
          easing.type: Easing.OutCubic
          onFinished: {
            root.past = null
            shader.fade = 0
          }
        }

        anchors.fill: parent
        visible: icon.status === Image.Ready
        layer.enabled: true
        layer.textureSize: Qt.size(root.side, root.side)
        layer.smooth: true
        layer.mipmap: root.mipmap

        // Handed over once decoded: a shader given an image still loading keeps
        // drawing nothing.
        property var source: icon.status === Image.Ready ? icon : null
        property real size: root.side
        property real sourceSize: icon.pixels
        property real hues: look.study.hues
        property vector4d hue: look.study.hue
        property vector4d lightness: look.study.lightness
        property vector4d spread: look.study.spread
        property vector4d frame: look.study.frame
        property vector4d traits: look.study.traits
        property vector4d switches: look.switches
        property vector4d role0: tone(0)
        property vector4d role1: tone(1)
        property vector4d role2: tone(2)
        property vector4d role3: tone(3)
        property vector4d dark: tone(4)
        property vector4d paper: tone(5)
        property vector4d low: tone(6)
        property vector4d mainTone: tone(7)
        property vector4d mark: tone(8)
        property vector4d shadow: tone(9)
        property vector4d gradient: tone(10)

        fragmentShader: Qt.resolvedUrl("shaders/match-icon.frag.qsb")
        onStatusChanged: if (status === ShaderEffect.Error) {
          console.warn("App icons can't be matched to the theme:", log)
          root.matcher.broken = true
        }
      }
    }
  }
}
