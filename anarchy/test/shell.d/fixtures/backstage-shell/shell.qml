import QtQuick
import Quickshell
import Quickshell.Io

// Backstage's service against a helper that talks nonsense, dies and comes back.
ShellRoot {
  id: root

  property var failures: []
  property var service: null
  property int step: -1
  property double since: 0

  // As the dock has it.
  readonly property string level: service ? service.levelOf(["0"]) + service.alwaysFull(["a"]) : ""

  function check(cond, msg) { if (!cond) failures.push(msg) }

  // The parts of the shell it listens to.
  QtObject { id: library; signal launched(string id) }
  QtObject { id: media; signal acted() }
  QtObject { id: notifications; signal answered(int pid, string app) }
  QtObject { id: overview; property bool shown: false }
  QtObject { id: scatter; property bool shown: false }
  QtObject { id: lock; property bool sessionLocked: false }
  QtObject {
    id: fakeShell
    property var appLibrary: library
    function firstPartyServiceFor(id) {
      return { "anarchy.media": media, "anarchy.notifications": notifications, "anarchy.overview": overview, "anarchy.scatter": scatter, "anarchy.lock": lock }[id] || null
    }
  }

  // Each waits for its condition, then does what the next one waits for.
  readonly property var steps: [
    ["the first word of it", function() { return service.brief && service.count === 1 }, function() {
      check(service.levelOf(["0"]) === "paused" && service.levelOf(["a"]) === "full" && service.levelOf([]) === "full", "levels by window")
      check(service.alwaysFull(["a"]) && !service.alwaysFull(["0"]), "always at full speed, by window")
      library.launched("org.web")
      media.acted()
      notifications.answered(42, "Web")
      notifications.answered(0, "Web")
      service.tray({ id: "status_1", title: "Web" })
      // From one to the other, windows are looked at all along.
      overview.shown = true
      scatter.shown = true
      overview.shown = false
      scatter.shown = false
      lock.sessionLocked = true
      service.act(["garbage", "1"])
    }],
    ["nonsense leaves it standing", function() { return service.count === 41 }, function() { service.act(["garbage", "2"]) }],
    ["and again", function() { return service.count === 42 }, function() { service.panelOpened(true); service.act(["refuse"]) }],
    ["a refusal is told", function() { return service.problem === "it can't be paused" }, function() { service.panelOpened(false); service.actOn("now", ["1", "0x2"]); service.act(["die"]) }],
    ["back after a crash", function() { check(service.brief !== null, "a crash does not blank the bar"); return service.count === 2 }, function() { check(service.problem === "", "the refusal went with the panel"); service.act(["leave", "3.5"]) }],
    ["gone for good shows as gone", function() { return service.brief === null && service.count === 0 && service.levelOf(["0"]) === "full" }, function() { library.launched("nobody.hears"); overview.shown = true; back.start() }],
    ["its start is what brings it back", function() { return service.count === 3 }, function() {}]
  ]

  function finish() {
    poll.stop()
    result.setText(JSON.stringify({ ok: failures.length === 0, failures: failures }))
  }

  FileView { id: result; path: Quickshell.env("ANARCHY_QML_TEST_RESULT"); atomicWrites: true }
  Timer { id: back; interval: 2000; onTriggered: root.service.refresh() }

  Component.onCompleted: {
    var comp = Qt.createComponent("file://" + Quickshell.env("ANARCHY_PATH") + "/shell/plugins/backstage/Service.qml")
    if (comp.status !== Component.Ready) { check(false, comp.errorString()); finish(); return }
    service = comp.createObject(root, { shell: fakeShell })
    step = 0
    since = Date.now()
    poll.start()
  }

  Timer {
    id: poll
    interval: 20
    repeat: true
    onTriggered: {
      var now = root.steps[root.step]
      if (now[1]()) {
        now[2]()
        root.step += 1
        root.since = Date.now()
        if (root.step === root.steps.length) root.finish()
      } else if (Date.now() - root.since > 5000) {
        root.check(false, now[0])
        root.finish()
      }
    }
  }
}
