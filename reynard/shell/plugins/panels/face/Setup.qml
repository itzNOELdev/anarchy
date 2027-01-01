pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.Commons
import "SetupModel.js" as Model

// The state of one face setup, driven by Face Unlock's helper. It checks the
// password, runs the camera and decides when the face is learned; this asks,
// and keeps what it says for the view. After that it looks once more, as the
// lock screen will, so nobody finds out there that it doesn't know them.
Item {
  id: root
  visible: false

  // Plays a setup from a timer, touching neither the camera nor a password.
  property bool demo: false
  property var command: ["/usr/libexec/mask", "ask"]

  // One more look, beside what is there, called `name` or something fitting.
  property bool adding: false
  property string name: ""
  // Learns nothing, and only looks once whether it knows them.
  property bool onlyTry: false

  // idle | asking | password | checking | learning | trying | done | unsure | failed
  // (unsure: learned, and not recognized right after)
  property string phase: "idle"
  // What the view says while the camera runs, as the helper calls it.
  property string hint: ""
  property string failure: ""
  property bool wrongPassword: false
  property var looks: []
  property bool infrared: false
  property var turn: [0, 0]
  property var ring: Model.ring("")

  readonly property bool busy: ["checking", "learning", "trying"].indexOf(phase) !== -1

  function begin() {
    cancel()
    failure = ""
    wrongPassword = false
    ring = Model.ring("")
    if (onlyTry) return tryIt()
    phase = "asking"
    if (demo) known({ state: "is", looks: [], best: { infrared: false } })
    else ask({ "do": "state" })
  }

  function cancel() {
    helper.wanted = null
    helper.running = false
    pretending.stop()
    phase = "idle"
    hint = ""
    turn = [0, 0]
  }

  // The camera stops when the process that asked goes. The next question waits
  // for the last one's to be gone.
  function ask(what) {
    helper.wanted = what
    if (helper.running) helper.running = false
    else helper.next()
  }

  function submit(password) {
    if (phase !== "password" || password === "") return
    wrongPassword = false
    phase = "checking"
    if (demo) pretending.start()
    else ask({
      "do": "learn",
      name: name || Model.newName(adding ? looks : [], I18n.t("face.usualLook"), I18n.t("face.anotherLook")),
      add: adding && looks.length > 0,
      password: password
    })
  }

  function tryIt() {
    phase = "trying"
    hint = ""
    turn = [0, 0]
    if (demo) pretending.start()
    else ask({ "do": "look", "for": "try" })
  }

  function known(said) {
    var stop = Model.obstacle(said, adding)
    if (stop !== "") return fail(stop)
    looks = Model.looksOf(said)
    infrared = !!(said.best || said.camera).infrared
    phase = "password"
  }

  function fail(why) {
    failure = why
    phase = "failed"
    hint = ""
    turn = [0, 0]
  }

  // Whether that was the last word on what was asked.
  function hear(said) {
    if (!said) return false
    if (said.state === "not") {
      if (said.why === "wrong-password") {
        wrongPassword = true
        phase = "password"
      } else if (phase === "trying" && !onlyTry) {
        // The face is learned all the same.
        phase = "unsure"
      } else {
        fail(said.why)
      }
      return true
    }
    if (phase === "asking") {
      known(said)
      return true
    }
    if (phase === "checking" || phase === "learning") {
      if (said.state === "learning") {
        phase = "learning"
        hint = String(said.hint || "")
        turn = Array.isArray(said.turn) ? said.turn : [0, 0]
        ring = Model.ring(said.parts)
        return false
      }
      if (said.state === "learned") {
        ring = ring.map(function() { return 1 })
        tryIt()
        return true
      }
      if (said.state === "not-learned") {
        ring = Model.ring("")
        fail(said.why)
        return true
      }
    }
    if (phase === "trying") {
      if (said.state === "looking") {
        hint = String(said.why || "")
        return false
      }
      if (said.state === "found" || said.state === "unknown") {
        phase = said.state === "found" ? "done" : "unsure"
        return true
      }
    }
    return false
  }

  Process {
    id: helper
    property var wanted: null
    property bool ended: false

    function next() {
      if (!wanted) return
      ended = false
      command = root.command
      running = true
    }

    stdinEnabled: true
    onStarted: {
      if (!wanted) return
      write(JSON.stringify(wanted) + "\n")
      // The password isn't kept.
      wanted = null
    }
    stdout: SplitParser {
      onRead: function(line) { if (!helper.ended && !helper.wanted && root.phase !== "idle") helper.ended = root.hear(Model.parse(line)) }
    }
    onExited: {
      if (wanted) Qt.callLater(next)
      else if (!ended && (root.phase === "asking" || root.busy)) root.phase === "trying" && !root.onlyTry ? root.phase = "unsure" : root.fail("broken")
    }
  }

  Timer {
    id: pretending
    property real began: 0
    interval: 40
    repeat: true
    onRunningChanged: if (running) began = Date.now()
    onTriggered: {
      var at = Date.now() - began
      if (root.phase === "trying") {
        if (at < 1200) return
        stop()
        root.hear({ state: "found" })
      } else if (at > 500) {
        const said = Model.pretend(at - 500)
        if (said.state === "learned") stop()
        root.hear(said)
      }
    }
  }
}
