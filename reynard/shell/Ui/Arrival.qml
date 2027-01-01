pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons

// How something on the bar comes and goes. Its neighbours make room for it
// while its mark comes out of a point where it is to stand, and close up again
// as the mark goes back into one. A button follows the one it is given.
//
// The item itself is where `button` stands for it to fill: at its full size from
// the start, so that it doesn't slide along as the room opens.
Item {
  id: root

  property Item button: null
  property bool present: true
  // Until then all of it is instant: what is there at login was there already.
  property bool settled: false
  // For one a hover shows and hides: its room is there at once, and closes once
  // the mark, which only fades, is gone.
  property bool quiet: false
  property bool vertical: false
  // The edge it keeps to as the room opens, as BarWidget.fixedEdge.
  property string edge: "center"
  property int arrivalTime: 320
  property int leaveTime: 300

  // At an even pace, so it can turn back on the way.
  property real progress: 1
  readonly property bool shown: present || progress > 0
  readonly property real opening: quiet ? 0.55 : 0.3
  readonly property real room: quiet && present ? 1 : Util.smooth(progress / opening)
  readonly property real fade: quiet ? presence : room
  // Whether its mark should be there: only once there is room, so that one
  // beside others that arrive with it doesn't move with them.
  readonly property bool here: quiet || (present && progress >= opening)
  // How visible what can't come out of a point is.
  readonly property real presence: Util.smooth((progress - opening) / (1 - opening))
  // From 0, away, over 1, there, to 2, away again: a mark that was there leaves
  // onward, and one that turns back on the way goes back the way it came.
  readonly property real journey: quiet ? 1 : onward ? 2 - Util.smooth(progress) : Util.smooth(progress)
  property bool onward: false
  property bool made: false

  signal gone()

  visible: false
  implicitWidth: button ? wide(button.implicitWidth) : 0
  implicitHeight: button ? high(button.implicitHeight) : 0
  x: button && parent && !vertical ? stand(button.implicitWidth, parent.width) : 0
  y: button && parent && vertical ? stand(button.implicitHeight, parent.height) : 0
  width: !button || !parent ? 0 : vertical ? parent.width : button.implicitWidth
  height: !button || !parent ? 0 : vertical ? button.implicitHeight : parent.height
  onPresentChanged: root.go()
  Component.onCompleted: {
    root.made = true
    if (root.present && root.settled && !Style.reduceMotion) root.progress = 0
    root.go()
  }

  // In whole pixels, or what stands beside it trembles.
  function wide(size) { return root.vertical || root.room === 1 ? size : Math.round(size * root.room) }
  function high(size) { return !root.vertical || root.room === 1 ? size : Math.round(size * root.room) }

  // Where something of its full size starts in the room there is.
  function stand(size, room) {
    return root.edge === "start" ? 0 : root.edge === "end" ? room - size : (room - size) / 2
  }

  function go() {
    var to = root.present ? 1 : 0
    moving.stop()
    if (root.progress === to) return
    if (root.progress === 1) root.onward = true
    if (!root.made || !root.settled || Style.reduceMotion) {
      root.progress = to
      root.arrive()
      return
    }
    if (root.quiet && root.present) root.progress = Math.max(root.progress, root.opening)
    moving.to = to
    moving.duration = Style.duration((root.quiet ? 300 : root.present ? root.arrivalTime : root.leaveTime) * Math.abs(to - root.progress))
    moving.start()
  }

  function arrive() {
    root.onward = false
    if (root.progress === 0) root.gone()
  }

  NumberAnimation {
    id: moving
    target: root
    property: "progress"
    onFinished: root.arrive()
  }
}
