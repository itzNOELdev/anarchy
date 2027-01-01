pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Commons
import "IconMatch.js" as Match

// Which app icons are drawn in the theme's colors though the icon set has no
// drawing of them, and what each is made of. `reynard icons match` turns it on;
// reynard-icons-match writes the file read here. Ui/MatchedIcon draws an icon,
// and Ui/IconReader hands over its pixels, once a session for each icon.
Item {
  id: root

  // The theme's icon colors, or null while nothing is to be matched.
  property var theme: null
  property var skips: ({})
  // Icon names the set in use draws itself.
  property var drawn: ({})
  // An effect that can't be drawn here leaves every app its own icon.
  property bool broken: false
  readonly property bool active: theme !== null && !broken

  // Icon URL -> what IconMatch.js found, or null for one with nothing to match.
  property var studies: ({})
  // Icon URL -> its look(), for as long as the theme lasts.
  property var looks: ({})
  property var turns: []

  signal studied(string source)

  function read(text) {
    var roles = {}, skips = {}, drawn = {}
    String(text || "").split("\n").forEach(function(line) {
      var color = /^color (\w+) (#[0-9a-fA-F]{6})$/.exec(line)
      if (color) roles[color[1]] = color[2]
      else if (line.indexOf("skip ") === 0) skips[line.slice(5)] = true
      else if (line.indexOf("drawn ") === 0) drawn[line.slice(6)] = true
    })
    root.skips = skips
    root.drawn = drawn
    root.looks = {}
    root.theme = Match.parseTheme(roles)
  }

  function known(source) { return Object.prototype.hasOwnProperty.call(root.studies, source) }

  // What the shader is given for an icon in this theme: `study` goes with the
  // icon and `tones` with the theme too. Null until the icon has been studied,
  // and for one with nothing to match.
  function look(source) {
    var icon = root.active && known(source) ? root.studies[source] : null
    if (!icon) return null
    if (root.looks[source]) return root.looks[source]

    function vector(a) { return Qt.vector4d(a[0], a[1], a[2], a.length > 3 ? a[3] : 0) }
    var tones = Match.tones(icon, root.theme)
    return root.looks[source] = {
      study: {
        hues: icon.hues,
        hue: vector(icon.hue),
        lightness: vector(icon.lightness),
        spread: vector(icon.spread),
        frame: Qt.vector4d(icon.centerX, icon.centerY, icon.extent, icon.busy),
        traits: Qt.vector4d(icon.mono, icon.tone, icon.plate, icon.rainbow)
      },
      switches: Qt.vector4d(tones.flip ? 1 : 0, tones.plate, 0, 0),
      tones: tones.roles.concat([tones.dark, tones.paper, tones.low, tones.main, tones.mark, tones.shadow, tones.gradient]).map(vector)
    }
  }

  // A study takes a few milliseconds, so they go one at a time with the event
  // loop free in between: a launcher full of new icons never holds up a frame.
  function study(source, pixels) {
    if (known(source)) {
      root.studied(source)
      return
    }
    root.turns.push({ source: source, pixels: pixels })
    if (!turn.running) turn.start()
  }

  Timer {
    id: turn
    interval: 1
    onTriggered: {
      var next = root.turns.shift()
      if (!root.known(next.source)) root.studies[next.source] = next.pixels ? Match.study(next.pixels) : null
      root.studied(next.source)
      if (root.turns.length > 0) turn.start()
    }
  }

  WatchedFile {
    path: (Quickshell.env("HOME") || "") + "/.local/state/reynard/current/icons.match"
    onTextChanged: root.read(text)
    Component.onCompleted: root.read(text)
  }
}
