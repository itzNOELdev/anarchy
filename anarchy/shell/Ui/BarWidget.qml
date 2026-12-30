import QtQuick
import qs.Commons

// Base item every bar widget extends. Codifies the properties the bar host
// injects into each widget slot:
//   bar         - the host Bar instance (foreground/background/run/etc).
//   moduleName  - widget's canonical id, used by the host registry to look
//                 up settings and to disambiguate inline IPC routes.
//   settings    - per-widget overrides read from shell.json's layout entry.
//   fixedEdge   - the edge of the widget that stays put when it grows:
//                 "start" (left, or top on a vertical bar), "end", or
//                 "center" when it grows both ways. Content laid out
//                 against it stays put while the widget grows.
//   inTraySection - whether it sits in the tray's drawer, which already
//                   hides it until hovered.
//   underFullscreen - whether a fullscreen window covers this widget's bar
//                     surface.
//
// A widget that comes and goes sets `present` rather than `visible`, and takes
// its size along the bar through along(), so its neighbours make room for it
// and close up behind it, and draws its mark at `journey`. What it shows goes at
// its full size at stand(), where it is to end up, or it would slide along as the
// room opens.
//
// Widgets are free to add their own properties, signals, and child items.
Item {
  id: root

  property QtObject bar: null
  property string moduleName: ""
  property var settings: ({})
  property string fixedEdge: "center"
  property bool inTraySection: false
  property bool underFullscreen: false

  // Bar geometry, lifted off the host. Widgets read these constantly to pick
  // between horizontal/vertical layouts; defining them on the base keeps the
  // `bar ? bar.x : fallback` ternary out of every widget body.
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  property bool present: true
  // How far it has arrived, at an even pace, so it can turn back on the way.
  property real arrival: 1
  readonly property real room: Util.smooth(root.arrival / 0.4)
  // From 0, away, over 1, there, to 2, away again: a mark that was there leaves
  // onward, and one that turns back on the way goes back the way it came.
  readonly property real journey: root.onward ? 2 - Util.smooth(root.arrival) : Util.smooth(root.arrival)
  property bool onward: false
  property int arrivalTime: 280
  property int leaveTime: 220
  // What is there when the bar is built was there already.
  property bool settled: false

  visible: root.present || root.arrival > 0
  onPresentChanged: root.arrive()
  onBarChanged: {
    root.settled = false
    if (root.bar) settling.start()
  }
  Component.onCompleted: root.arrive()

  Timer {
    id: settling
    interval: 0
    onTriggered: root.settled = true
  }

  function along(size) {
    return size * root.room
  }

  // Where something of its full size starts along the bar.
  function stand(size) {
    var spare = (root.vertical ? root.height : root.width) - size
    return root.fixedEdge === "start" ? 0 : root.fixedEdge === "end" ? spare : spare / 2
  }

  function arrive() {
    var to = root.present ? 1 : 0
    arriving.stop()
    if (root.arrival === 1) root.onward = !root.present
    if (!root.settled || Style.reduceMotion) {
      root.arrival = to
      return
    }
    arriving.to = to
    arriving.duration = Style.duration((root.present ? root.arrivalTime : root.leaveTime) * Math.abs(to - root.arrival))
    arriving.start()
  }

  NumberAnimation {
    id: arriving
    target: root
    property: "arrival"
    onFinished: root.onward = false
  }

  // Run `method` on every live instance of this widget. An IPC target only
  // ever routes to one handler, but a bar surface exists per monitor, so the
  // instance that owns the target relays the call to its peers — otherwise a
  // refresh would land on a single screen and leave the others stale.
  function broadcast(method) {
    var items = bar && typeof bar.moduleWidgets === "function"
      ? bar.moduleWidgets(moduleName) : [root]
    for (var i = 0; i < items.length; i++) {
      if (items[i] && typeof items[i][method] === "function") items[i][method]()
    }
  }

  // Read a single value from this widget's inline shell.json entry, with a
  // fallback for missing/null values. Every widget that takes user-tunable
  // settings needs this; defining it once on the base keeps the wiring
  // consistent.
  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }
}
