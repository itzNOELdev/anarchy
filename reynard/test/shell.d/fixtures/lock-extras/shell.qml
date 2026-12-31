import QtQuick
import QtTest
import Quickshell

ShellRoot {
  id: root

  readonly property string resultPath: Quickshell.env("REYNARD_QML_TEST_RESULT")
  property var failures: []
  property var log: []

  function check(condition, message) { if (!condition) failures.push(String(message)) }
  function find(node, name) {
    if (!node) return null
    if (node.objectName === name) return node
    var kids = node.children || []
    for (var i = 0; i < kids.length; i++) {
      var found = find(kids[i], name)
      if (found) return found
    }
    return null
  }

  QtObject {
    id: song
    property bool canGoPrevious: false
    property bool canGoNext: true
    property bool isPlaying: true
  }
  QtObject {
    id: media
    property var activePlayer: null
    readonly property bool hasMedia: activePlayer !== null
    property string title: "<b>Night</b>\nDrive"
    property string artist: "Somebody"
    property string artUrl: "https://example.com/a.png"
    function playerKey(player) { return player ? "song" : "" }
    function runAction(action, feedback, key) { root.log.push(action + ":" + feedback + ":" + key) }
  }
  QtObject {
    id: keyboard
    property bool capsLock: false
    property int index: 0
    property int asked: 0
    property var layouts: [{ code: "EN", name: "English (US)" }, { code: "DE", name: "German" }]
    function choose(i) { root.log.push("layout:" + i); index = i }
    function refresh() { asked += 1 }
  }

  FloatingWindow {
    id: window
    implicitWidth: 1200
    implicitHeight: 800
    Item { id: host; anchors.fill: parent; focus: true }
  }

  TestEvent { id: events }
  TestCase { id: tc; when: false; name: "lock-extras" }
  function key(k, text, modifiers) { text ? events.keyClickChar(text, modifiers || Qt.NoModifier, -1) : events.keyClick(k, modifiers || Qt.NoModifier, -1) }
  function last() { return log.length ? log[log.length - 1] : "" }

  property var view: null
  property real big: 0
  property string password: ""
  property string submitted: ""
  property var steps: []
  function then(wait, run) { steps.push({ wait: wait, run: run }) }

  Timer {
    id: stepper
    onTriggered: {
      try {
        root.steps.shift().run()
      } catch (error) {
        root.check(false, "threw: " + error)
        root.steps = []
      }
      if (root.steps.length === 0) root.finish()
      else { interval = root.steps[0].wait; start() }
    }
  }

  function finish() {
    var payload = JSON.stringify({ ok: failures.length === 0, failures: failures })
    Quickshell.execDetached(["bash", "-c", "printf %s \"$1\" >\"$2\"", "_", payload, resultPath])
  }

  Timer {
    running: true
    interval: 300
    onTriggered: {
      var component = Qt.createComponent("file://" + Quickshell.env("REYNARD_PATH") + "/shell/plugins/lock/LockView.qml", Component.PreferSynchronous)
      if (component.status !== Component.Ready) {
        root.check(false, component.errorString())
        root.finish()
        return
      }
      var view = component.createObject(host, { width: host.width, height: host.height, loadBackground: false, media: media, keyboard: keyboard })
      root.view = view
      view.passwordTextEdited.connect(function(text) { root.password = text; view.passwordText = text })
      view.submitPassword.connect(function(text) { root.submitted = text })
      view.forcePasswordFocus()
      var hint = root.find(view, "lockHint")
      root.check(!hint.visible, "without a hint nothing asks about it")
      root.check(!view.extras, "nothing but the password is loaded before the lock holds")
      var set = view.settings
      view.settings = Object.assign({}, set, { hint: "<i>the first cat</i>" })
      root.check(hint.visible, "a hint is offered")
      view.extrasWanted = true
      root.steps = []

      root.then(700, function() {
        var extras = view.extras
        root.check(!!extras, "the rest is loaded once the lock holds")
        if (!extras) { root.steps = root.steps.slice(0, 1); return }
        extras.run = function(action) { root.log.push("power:" + action) }
        root.check(extras.powerRows.every(function(row) { return row.action === "suspend" || row.action === "switch-user" }), "nothing offered without the password ends what is running")
        root.check(extras.sleepOffered && root.find(view, "lockPower").visible, "sleep is offered without being asked about")
        extras.othersHere = true
        root.check(extras.spots.join() === "layout,power", "without music there is no player to reach, got " + extras.spots)
        root.check(!root.find(view, "lockMedia").visible, "and none is shown")
        media.activePlayer = song
        root.check(extras.spots.join() === "playPause,next,layout,power", "only what the player can do is reached, got " + extras.spots)
        root.check(root.find(view, "lockMedia").title === "<b>Night</b> Drive", "a title is one plain line")
        root.check(root.find(view, "lockMedia").picture === "", "a picture from the web is not fetched")

        // The keyboard: round everything and back to the password.
        root.key(Qt.Key_Tab)
        root.check(view.spot === "hint", "Tab reaches the hint first, got " + view.spot)
        root.key(Qt.Key_Return)
        root.check(view.hintShown, "Enter shows the hint")
        root.check(root.submitted === "", "and doesn't send the password")
        root.key(Qt.Key_Tab)
        root.key(Qt.Key_Return)
        root.check(root.last() === "playPause:false:song", "Enter presses play, got " + root.last())
        root.key(Qt.Key_Right)
        root.key(Qt.Key_Return)
        root.check(root.last() === "next:false:song", "the arrow goes to the next one, got " + root.last())
        root.key(Qt.Key_Tab)
        root.key(Qt.Key_Return)
        root.check(extras.openList === "layout", "Enter opens the layouts")
        root.key(Qt.Key_Down)
        root.key(Qt.Key_Return)
        root.check(root.last() === "layout:1", "and chooses one, got " + root.last())
        root.check(extras.openList === "", "which closes them")
        root.key(Qt.Key_Tab)
        root.key(Qt.Key_Return)
        root.check(extras.openList === "power", "power opens")
        root.key(Qt.Key_Escape)
        root.check(extras.openList === "" && view.spot === "power", "Escape closes the list and no more")
        root.key(Qt.Key_Return)
        root.key(Qt.Key_Down)
        root.key(Qt.Key_Return)
        root.check(extras.sleepComing && root.last() !== "power:suspend", "sleep doesn't come at once, got " + root.last())
        root.key(Qt.Key_Return)
        root.check(!extras.sleepComing && extras.openList === "" && root.submitted === "", "and Enter stops it")
        root.key(Qt.Key_Return)
        root.key(0, "Q")
        root.check(root.password === "Q" && extras.openList === "" && view.spot === "", "a letter is the password's wherever the keyboard was, got '" + root.password + "'")
        root.check(view.capsLock, "a capital without Shift says Caps Lock is on")
        view.failureMessage = "Wrong"
        root.key(Qt.Key_Return)
        root.check(root.submitted === "Q", "Enter sends the password again")
        root.key(Qt.Key_CapsLock)
        root.check(keyboard.asked > 0 && !view.capsLock, "its key asks again instead of trusting an old letter")
      })
      root.then(400, function() {
        var extras = view.extras
        var power = root.find(view, "lockPower")
        root.check(power.height === power.restSize, "a closed list is a button again, at " + power.height)
        // Opening it asked this computer, which may have nobody else.
        extras.sleepOffered = true
        extras.othersHere = false
        tc.mouseClick(power, power.width / 2, power.height / 2)
        root.check(extras.openList === "" && extras.sleepComing, "one thing to do is done without a list")
        root.key(0, "s")
        root.check(!extras.sleepComing, "typing stops it")
        view.passwordText = root.password = ""
        tc.mouseClick(power, power.width / 2, power.height / 2)
      })
      root.then(3400, function() {
        var extras = view.extras
        var power = root.find(view, "lockPower")
        root.check(!extras.sleepComing && root.last() === "power:suspend", "left alone it comes, got " + root.last())
        extras.othersHere = true
      })
      root.then(400, function() {
        var extras = view.extras
        var power = root.find(view, "lockPower")
        tc.mouseClick(power, power.width / 2, power.height / 2)
        root.check(extras.openList === "power", "a click opens it")
      })
      root.then(400, function() {
        var extras = view.extras
        var power = root.find(view, "lockPower")
        root.check(power.height === power.listHeight, "it has grown into its list")
        root.check(power.x + power.width <= host.width && power.y >= 0, "which stays on the screen")
        tc.mouseClick(view, 300, 60)
        root.check(extras.openList === "", "a click elsewhere closes it")
        media.activePlayer = null
        root.check(root.find(view, "lockMedia").title !== "", "a player that goes takes its card along whole")
        root.key(Qt.Key_Return)
      })
      root.then(100, function() {
        root.key(Qt.Key_Backspace)
        view.passwordText = ""
        view.hintShown = false
        view.failureMessage = ""
        root.check(!view.resting, "it doesn't settle while somebody is there")
        view.settled = true
      })
      root.then(500, function() {
        var power = root.find(view, "lockPower")
        root.check(view.rest === 1 && power.opacity === 0, "left alone, only the time and the picture stay")
        var time = root.find(view, "lockTime")
        root.big = time.drawn
        tc.mouseClick(power, power.width / 2, power.height / 2)
        root.check(view.extras.openList === "" && !view.resting, "a click where a button was only brings it back")
        view.settled = true
        root.password = ""
        root.key(0, "o")
        root.check(root.password === "o" && !view.resting, "a key brings it back and is typed, got '" + root.password + "'")
        view.settled = true
        root.check(!view.resting, "a password being typed is not hidden")
        view.passwordText = ""
        view.failureMessage = "Wrong"
        root.check(!view.resting, "nor is what went wrong")
        view.failureMessage = ""
        view.settled = false
      })
      root.then(500, function() {
        root.check(view.rest === 0 && root.find(view, "lockTime").drawn < root.big, "and the time is smaller again")
      })
      root.then(300, function() {
        // Nobody there: what was opened is closed for whoever comes next.
        view.hintShown = true
        view.extras.toggle("power")
        view.awake = false
        root.check(!view.hintShown && view.extras.openList === "", "a dark screen closes the hint and the list")
        view.awake = true
        view.main = false
      })
      root.then(500, function() {
        root.check(!view.extras, "a screen nobody is at drops the rest")
        root.check(root.find(view, "lockTime").opacity === 1, "and keeps the time")
        root.password = ""
        root.key(0, "a")
        root.check(root.password.indexOf("a") !== -1, "typing there still reaches the password")
      })
      stepper.interval = root.steps[0].wait
      stepper.start()
    }
  }
}
