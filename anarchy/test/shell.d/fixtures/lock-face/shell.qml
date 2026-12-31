import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
  id: root

  readonly property string dir: Quickshell.env("ANARCHY_TEST_FACE")
  property var failures: []
  property int checks: 0
  property var steps: []
  property var face: null
  property int matches: 0

  Item { id: host }

  function check(condition, message) {
    checks += 1
    if (!condition) failures.push(message)
  }
  // What the helper was asked since the last time.
  property int seen: 0
  function asked() {
    var lines = log.text().split("\n").filter(function(l) { return l !== "" })
    var fresh = lines.slice(seen)
    seen = lines.length
    return fresh.map(function(l) { return l.charAt(0) === "{" ? JSON.parse(l).do : l }).join(", ")
  }
  function says(name, lines) { files[name].setText(lines.join("\n") + "\n") }
  readonly property var files: ({ ready: readyFile, look: lookFile, password: passwordFile })
  function then(wait, run) { steps.push({ wait: wait, run: run }) }
  function finish() { result.setText(JSON.stringify({ ok: failures.length === 0, checks: checks, failures: failures }) + "\n") }

  FileView { id: log; path: root.dir + "/asked"; blockLoading: true; watchChanges: true; onFileChanged: reload() }
  FileView { id: readyFile; path: root.dir + "/ready"; blockWrites: true; printErrors: false }
  FileView { id: lookFile; path: root.dir + "/look"; blockWrites: true; printErrors: false }
  FileView { id: passwordFile; path: root.dir + "/password"; blockWrites: true; printErrors: false }
  FileView { id: result; path: Quickshell.env("ANARCHY_QML_TEST_RESULT"); blockWrites: true }

  Connections {
    target: root.face
    function onMatched() { root.matches += 1 }
  }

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

  // Somebody was away for long enough.
  function away() { face.lastInput = 0; face.lockedAt = Date.now() - 60000 }

  Component.onCompleted: {
    says("ready", ['{"state":"ready"}'])
    says("look", ['{"state":"looking","why":null}', "wait"])
    says("password", ['{"state":"done"}'])
    var component = Qt.createComponent("file://" + Quickshell.env("ANARCHY_PATH") + "/shell/plugins/lock/FaceLook.qml", Component.PreferSynchronous)
    if (component.status !== Component.Ready) {
      failures.push(component.errorString())
      return finish()
    }
    face = component.createObject(host, { command: [dir + "/helper"] })

    then(300, function() {
      root.check(root.asked() === "", "nothing is asked while nothing is locked")
      root.face.used()
      root.face.held = true
    })
    then(500, function() {
      root.check(root.asked() === "ready", "locking asks whether it is set up, and starts no camera")
      root.check(root.face.configured && root.face.mode === "waiting", "the symbol waits")
      root.face.used()
    })
    then(500, function() {
      root.check(root.asked() === "", "whoever just locked it isn't looked at on the way out")
      root.away()
      root.face.used()
      root.face.used()
    })
    then(500, function() {
      root.check(root.asked() === "look", "somebody coming back is looked at, once")
      root.check(root.face.looking && root.face.mode === "looking" && root.face.message !== "", "and it shows")
      root.face.typing = true
      root.check(!root.face.looking && root.face.mode === "waiting" && root.face.message === "", "typing takes over at once")
    })
    then(500, function() {
      root.check(root.asked() === "stopped look", "and the camera stops")
      root.away()
      root.face.used()
      root.face.start()
    })
    then(400, function() {
      root.check(root.asked() === "", "nor does it start while there is a password in the field")
      root.face.typing = false
      root.away()
      root.face.used()
      root.face.typing = true
      root.face.typing = false
    })
    then(400, function() {
      root.check(root.asked() === "", "the first key of a password starts no camera")
      root.says("look", ['{"state":"looking","why":null}', '{"state":"looking","why":"too-dark"}', '{"state":"unknown","why":"not-recognized"}'])
      root.face.start()
    })
    then(500, function() {
      root.check(root.asked() === "look", "asked to look, it does")
      root.check(root.face.mode === "no" && root.face.wrong && root.face.message !== "", "somebody else is told so")
      root.check(root.matches === 0, "and stays out")
      root.away()
      root.face.used()
    })
    then(500, function() {
      root.check(root.asked() === "look", "coming back again is another look")
      root.says("look", ['{"state":"unknown","why":"no-face"}'])
      root.face.start()
    })
    then(500, function() {
      root.check(root.asked() === "look" && root.face.mode === "waiting" && root.face.message === "", "nobody there is nothing to say")
      root.says("look", ['{"state":"not","why":"camera-busy"}'])
      root.face.start()
    })
    then(500, function() {
      root.asked()
      root.check(root.face.mode === "asleep" && !root.face.wrong && root.face.message !== "", "a camera in use is no mistake of theirs")
      root.says("look", ["nonsense", '{"found":true}', '{"state":"Found"}', '"found"'])
      root.face.start()
    })
    then(500, function() {
      root.asked()
      root.check(root.matches === 0 && root.face.mode === "no", "odd answers open nothing")
      root.says("look", ['{"state":"looking","why":null}', "wait"])
      root.face.start()
    })
    then(400, function() {
      root.asked()
      root.face.awake = false
      root.check(!root.face.looking, "a dark screen stops it")
    })
    then(400, function() {
      root.check(root.asked() === "stopped look", "with the camera")
      root.face.awake = true
    })
    then(400, function() {
      root.check(root.asked() === "look", "the screen coming on is somebody coming back")
      root.face.held = false
    })
    then(400, function() {
      root.check(root.asked() === "stopped look", "unlocking another way stops the camera")
      root.face.hear('{"state":"found"}')
      root.check(root.matches === 0, "and what it still says counts no more")
      root.says("look", ['{"state":"looking","why":null}', '{"state":"found"}', '{"state":"found"}'])
      root.face.held = true
    })
    then(500, function() {
      root.asked()
      root.face.start()
    })
    then(500, function() {
      root.check(root.matches === 1 && root.face.mode === "open", "the owner is let in, once")
      root.asked()
      root.face.passwordRight('car"rots')
    })
    then(400, function() {
      var last = log.text().trim().split("\n").pop()
      root.check(last === '{"do":"password","password":"car\\"rots"}', "a right password is passed on, got " + last)
      root.asked()
      root.face.held = false
      root.says("ready", ['{"state":"not","why":"off"}'])
      root.face.held = true
    })
    then(500, function() {
      root.check(!root.face.configured && root.asked() === "ready", "where it is off there is no symbol")
      root.away()
      root.face.used()
      root.face.start()
      root.face.passwordRight("carrots")
    })
    then(400, function() {
      root.check(root.asked() === "", "and nothing is asked again")
    })
    stepper.interval = steps[0].wait
    stepper.start()
  }
}
