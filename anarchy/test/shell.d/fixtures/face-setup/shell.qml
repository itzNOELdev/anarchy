import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
  id: root

  readonly property string dir: Quickshell.env("ANARCHY_TEST_FACE")
  property var failures: []
  property int checks: 0
  property var steps: []
  property var setup: null
  property int seen: 0

  Item { id: host }

  function check(condition, message) {
    checks += 1
    if (!condition) failures.push(message + " (" + setup.phase + ", " + setup.failure + ")")
  }
  // What the helper was asked since the last time.
  function asked() {
    var lines = log.text().split("\n").filter(function(l) { return l !== "" })
    var fresh = lines.slice(seen)
    seen = lines.length
    return fresh.map(function(l) {
      if (l.charAt(0) !== "{") return l
      var a = JSON.parse(l)
      return a.do === "learn" ? "learn " + a.name + " " + a.add + " " + a.password : a.do
    }).join(", ")
  }
  function says(name, lines) { files[name].setText(lines.join("\n") + "\n") }
  readonly property var files: ({ state: stateFile, look: lookFile, learn: learnFile })
  function then(wait, run) { steps.push({ wait: wait, run: run }) }
  function finish() { result.setText(JSON.stringify({ ok: failures.length === 0, checks: checks, failures: failures }) + "\n") }

  FileView { id: log; path: root.dir + "/asked"; blockLoading: true; watchChanges: true; onFileChanged: reload() }
  FileView { id: stateFile; path: root.dir + "/state"; blockWrites: true; printErrors: false }
  FileView { id: lookFile; path: root.dir + "/look"; blockWrites: true; printErrors: false }
  FileView { id: learnFile; path: root.dir + "/learn"; blockWrites: true; printErrors: false }
  FileView { id: result; path: Quickshell.env("ANARCHY_QML_TEST_RESULT"); blockWrites: true }

  Timer {
    id: stepper
    onTriggered: {
      log.reload()
      try {
        root.steps.shift().run()
      } catch (e) {
        root.failures.push("threw: " + e)
        root.steps = []
      }
      if (root.steps.length === 0) return root.finish()
      interval = root.steps[0].wait
      start()
    }
  }

  Component.onCompleted: {
    var webcam = '"best":{"node":"/dev/video0","name":"Webcam","id":"a","infrared":false}'
    says("state", ['{"state":"is","looks":[],' + webcam + '}'])
    says("learn", ['{"state":"not","why":"wrong-password"}'])
    says("look", ['{"state":"looking","why":null}', '{"state":"found"}'])
    var component = Qt.createComponent("file://" + Quickshell.env("ANARCHY_PATH") + "/shell/plugins/panels/face/Setup.qml", Component.PreferSynchronous)
    if (component.status !== Component.Ready) {
      failures.push(component.errorString())
      return finish()
    }
    setup = component.createObject(host, { command: [dir + "/helper"] })

    then(50, function() { root.setup.begin() })
    then(400, function() {
      root.check(root.asked() === "state" && root.setup.phase === "password", "it asks for the password first")
      root.setup.submit("")
      root.check(root.setup.phase === "password", "nothing typed starts nothing")
      root.setup.submit("nope")
    })
    then(400, function() {
      root.check(root.asked() === "learn Usual look false nope" && root.setup.phase === "password" && root.setup.wrongPassword, "a wrong password can be typed again")
      root.says("learn", ['{"state":"learning","hint":"turn-slowly","turn":[0.2,0],"parts":"111000000000000000000000"}', "wait"])
      root.setup.submit("carrots")
    })
    then(400, function() {
      root.check(root.setup.phase === "learning" && root.setup.hint === "turn-slowly" && !root.setup.wrongPassword, "it learns")
      root.check(root.setup.ring[2] === 1 && root.setup.ring[3] === 0, "the ring fills as the helper says")
      root.asked()
      root.setup.cancel()
    })
    then(400, function() {
      root.check(root.asked() === "stopped learn" && root.setup.phase === "idle", "closing it stops the camera")
      root.says("learn", ['{"state":"learned"}'])
      root.setup.begin()
    })
    then(400, function() { root.setup.submit("carrots") })
    then(500, function() {
      root.check(root.asked() === "state, learn Usual look false carrots, look" && root.setup.phase === "done", "a learned face is tried")
      root.says("look", ['{"state":"looking","why":null}', '{"state":"unknown","why":"not-recognized"}'])
      root.setup.tryIt()
    })
    then(400, function() {
      root.check(root.setup.phase === "unsure", "it says when it doesn't know them after all")
      root.says("learn", ['{"state":"not-learned","why":"picture"}'])
      root.says("state", ['{"state":"is","looks":["Usual look"],' + webcam + '}'])
      root.setup.adding = true
      root.setup.begin()
    })
    then(400, function() { root.asked(); root.setup.submit("carrots") })
    then(400, function() {
      root.check(root.asked() === "learn Look 2 true carrots", "another look is added, not put in place of the first")
      root.check(root.setup.phase === "failed" && root.setup.failure === "picture" && root.setup.ring.indexOf(1) === -1, "a picture is turned away")
      root.says("learn", ["nonsense", '{"state":"found"}'])
      root.setup.begin()
    })
    then(400, function() { root.setup.submit("carrots") })
    then(400, function() {
      root.check(root.setup.phase === "failed" && root.setup.failure === "broken", "odd answers learn nothing")
      root.says("state", ['{"state":"not","why":"broken"}'])
      root.setup.begin()
    })
    then(400, function() {
      root.check(root.setup.phase === "failed", "a broken helper is said")
      root.asked()
      root.says("look", ['{"state":"found"}'])
      root.setup.onlyTry = true
      root.setup.begin()
    })
    then(400, function() { root.check(root.asked() === "look" && root.setup.phase === "done", "trying it learns nothing") })
    stepper.start()
  }
}
