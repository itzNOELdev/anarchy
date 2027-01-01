pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.Commons
import "FaceModel.js" as FaceModel

// Looks for the owner's face while the screen is locked. The helper behind it
// decides, on its own; this only says when to look, and shows what it says.
// It looks when somebody comes back, once, and again only when asked to or
// when somebody comes back again. Nobody there, no camera.
Item {
  id: root

  // The lock holds, and nobody has been let in yet.
  property bool held: false
  // The displays are on.
  property bool awake: true
  // Something is in the password field, so the camera isn't wanted.
  property bool typing: false
  property var command: ["/usr/libexec/mask", "ask"]

  property bool configured: false
  readonly property bool looking: look.running && !look.stopped
  // FaceSymbol's, and what the field says with it.
  property string mode: "waiting"
  property string message: ""
  property bool wrong: false

  signal matched()

  property double lockedAt: 0
  property double lastInput: 0

  // Every key and every move of the mouse.
  function used() {
    var now = Date.now()
    var back = FaceModel.cameBack(now, lastInput, lockedAt)
    lastInput = now
    if (back) somebody()
  }

  // A key may be the first of the password: it gets the time to say so.
  function somebody() {
    if (held && configured && awake && !typing && !look.running) soon.restart()
  }

  function start() {
    soon.stop()
    if (!held || !configured || !awake || typing || look.running) return
    forget.stop()
    show("looking", I18n.t("lock.face.looking"), false)
    look.stopped = false
    look.ended = false
    look.running = true
  }

  // The camera stops when the process that asked goes.
  function stop() {
    soon.stop()
    if (!look.running || look.stopped) return
    look.stopped = true
    look.running = false
    rest()
  }

  function show(mode, message, wrong) {
    root.mode = mode
    root.message = message
    root.wrong = wrong
  }

  function rest() {
    forget.stop()
    show("waiting", "", false)
  }

  function word(why) {
    switch (FaceModel.reason(why)) {
    case "notRecognized": return I18n.t("lock.face.notRecognized")
    case "eyesClosed": return I18n.t("lock.face.eyesClosed")
    case "lookHere": return I18n.t("lock.face.lookHere")
    case "tooDark": return I18n.t("lock.face.tooDark")
    case "tooFar": return I18n.t("lock.face.tooFar")
    case "moreThanOne": return I18n.t("lock.face.moreThanOne")
    case "cameraBusy": return I18n.t("lock.face.cameraBusy")
    case "cameraMissing": return I18n.t("lock.face.cameraMissing")
    case "lockedOut": return I18n.t("lock.face.lockedOut")
    case "passwordDue": return I18n.t("lock.face.passwordDue")
    }
    return ""
  }

  function hear(line) {
    var said = FaceModel.parse(line)
    if (!said || !held || look.stopped || look.ended) return
    if (said.state === "looking") {
      show("looking", word(said.why) || I18n.t("lock.face.looking"), false)
      return
    }
    look.ended = true
    if (said.state === "found") {
      show("open", I18n.t("lock.face.hello"), false)
      matched()
    } else if (said.state === "unknown") {
      // Nobody came after all: no news.
      if (said.why === "no-face") rest()
      else turnAway("no", word(said.why))
    } else if (said.state === "not" && said.why !== "broken") {
      turnAway("asleep", word(said.why))
    } else {
      turnAway("no", I18n.t("lock.face.broken"))
    }
  }

  function turnAway(mode, message) {
    show(mode, message, mode === "no")
    forget.restart()
  }

  // It has just been typed and was right, which ends a lockout and starts the
  // helper's week again. It checks for itself.
  function passwordRight(password) {
    if (!configured) return
    tell.password = password
    tell.running = true
  }

  onHeldChanged: {
    if (held) {
      lockedAt = Date.now()
      lastInput = 0
      rest()
      if (!ready.running) ready.running = true
    } else {
      soon.stop()
      forget.stop()
      look.running = false
    }
  }
  onTypingChanged: if (typing) { stop(); if (mode !== "open") rest() }
  // The screen came back on: a key, the mouse, the lid or a monitor did it.
  onAwakeChanged: {
    if (awake) somebody()
    else stop()
  }

  Timer {
    id: soon
    interval: 120
    onTriggered: root.start()
  }

  Timer {
    id: forget
    interval: FaceModel.SHOW_MS
    onTriggered: root.rest()
  }

  Process {
    id: ready
    command: root.command
    stdinEnabled: true
    onStarted: write('{"do":"ready","for":"lock"}\n')
    stdout: SplitParser { onRead: function(line) { root.configured = FaceModel.configured(FaceModel.parse(line)) } }
  }

  Process {
    id: look
    // Told to stop, or has said its last word: nothing more of it counts.
    property bool stopped: false
    property bool ended: false
    command: root.command
    stdinEnabled: true
    onStarted: write('{"do":"look","for":"lock"}\n')
    stdout: SplitParser { onRead: function(line) { root.hear(line) } }
    onExited: if (root.held && !stopped && !ended) root.turnAway("no", I18n.t("lock.face.broken"))
  }

  Process {
    id: tell
    property string password: ""
    command: root.command
    stdinEnabled: true
    onStarted: {
      write(JSON.stringify({ "do": "password", password: password }) + "\n")
      password = ""
    }
  }
}
