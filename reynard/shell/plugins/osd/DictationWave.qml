pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "DictationModel.js" as DictationModel

// The voice as bars that travel left, newest at the right. Loudness comes in
// about twenty times a second, and advance() has the bars glide between
// arrivals.
Item {
  id: wave

  property int count: 28
  readonly property int barWidth: Style.space(3)
  readonly property int step: barWidth + Style.space(2)

  // One height for each slot, and two more: one leaving on the left and one
  // still waiting past the right edge.
  readonly property int slots: count + 2
  property var levels: []
  property int arrived: 0
  // How far the bars have travelled, in bars. It stays behind what has
  // arrived, so the next one is always there to bring in.
  property real travelled: 0
  readonly property int first: Math.floor(travelled)

  function push(level) {
    levels = levels.concat(level).slice(-(slots + 4))
    arrived += 1
    if (Style.reduceMotion) travelled = arrived
  }

  function levelAt(slot) {
    // The slot past the right edge holds the bar after `first`.
    return levels[levels.length - 1 - (arrived - 1 - (first + slot - count))] || 0
  }

  width: count * step - Style.space(2)
  height: Style.font.displayLarge
  clip: true

  function advance(seconds) {
    if (!Style.reduceMotion) travelled = DictationModel.glide(travelled, arrived, seconds)
  }

  Item {
    x: -(wave.travelled - wave.first) * wave.step
    height: parent.height

    Repeater {
      model: wave.slots
      Rectangle {
        required property int index
        readonly property real level: { const arrived = wave.arrived; return wave.levelAt(index) }
        x: index * wave.step
        width: wave.barWidth
        height: Math.max(Style.space(2), level * wave.height)
        anchors.verticalCenter: parent.verticalCenter
        // Between two pixels most of the time, so its edges have to blend.
        antialiasing: true
        color: Commons.Color.accent
        // The newest stand out from those on their way off.
        opacity: 0.2 + 0.8 * Math.min(1, index / wave.count)
      }
    }
  }
}
