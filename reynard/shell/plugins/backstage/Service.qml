pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Model.js" as Model

// The one line to Backstage's helper (backstage/), for every bar, panel and dock. It
// says how every app runs whenever that changes, and everything there is to show, every
// two seconds, only while a panel is open.
Item {
  id: root

  property var shell: null

  // A helper that is only being tried looks after another slice, and has a place of its own.
  readonly property string slice: Quickshell.env("REYNARD_BACKSTAGE_SLICE") || ""
  readonly property string path: Quickshell.env("XDG_RUNTIME_DIR") + "/reynard-backstage" + (slice ? "-" + slice.split("/").pop() : "") + "/socket"
  // { on, resting, paused, slowed, parked, mode, hold, apps }, or null without a helper.
  property var brief: null
  // The same and much more, while a panel is open.
  property var full: null
  // Why the last thing asked for was not done.
  property string problem: ""
  property int panels: 0
  readonly property bool on: !!brief && brief.on === true
  readonly property int count: Model.count(brief)

  function send(what) {
    if (!helper.connected) {
      refresh()
      return
    }
    helper.write(JSON.stringify(what) + "\n")
    helper.flush()
  }

  // One command, in the words of `reynard backstage`.
  function act(words) {
    problem = ""
    send({ "do": words })
  }

  // For the dock, which knows an app by its windows.
  function levelOf(addresses) { return Model.levelOf(brief, addresses) }
  function alwaysFull(addresses) { return Model.alwaysFull(brief, addresses) }
  function actOn(word, addresses) {
    for (const one of addresses) act([word, "0x" + String(one).replace(/^0x/, "")])
  }

  function panelOpened(open) {
    panels = Math.max(0, panels + (open ? 1 : -1))
    if (helper.connected) watch()
    else if (open) refresh()
    if (!panels) problem = ""
  }

  function watch() {
    send({ watch: panels > 0 ? "full" : "brief" })
  }

  function refresh() {
    if (helper.connected) return
    tries = 0
    helper.connected = true
  }

  // The helper says when it is there (its service calls refresh). A few tries cover the
  // moment the two start side by side.
  property int tries: 0
  Timer {
    id: again
    onTriggered: helper.connected = true
  }

  function lost() {
    if (helper.connected || again.running) return
    // It is back in a moment after a crash, and nothing should flicker for that.
    if (tries >= 2) brief = full = null
    if (tries >= 5) return
    again.interval = 500 * Math.pow(3, tries)
    tries += 1
    again.start()
  }

  Socket {
    id: helper
    path: root.path
    connected: true
    parser: SplitParser {
      onRead: function(line) {
        var said = Model.parse(line)
        if (said) {
          root.brief = said
          if (said.cores) root.full = said
          return
        }
        try {
          const answer = JSON.parse(line)
          if (answer && answer.error) {
            root.problem = String(answer.error)
            // The panel says it itself.
            if (!root.panels) Util.notify(I18n.t("backstage.name"), root.problem)
          }
          // What was asked for shows at once, not at the next look.
          else if (root.panels > 0) root.watch()
        } catch (e) {}
      }
    }
    onConnectedChanged: {
      if (connected) {
        root.tries = 0
        again.stop()
        root.watch()
        root.tellLooking()
      } else root.lost()
    }
    onError: Qt.callLater(root.lost)
  }

  // What only the shell knows, for the helper to wake an app before it is asked something.
  // Nothing is said while nothing is paused.
  readonly property bool asleep: !!brief && brief.paused > 0
  function touch(who) { if (asleep && who) send({ "do": ["touch", String(who)] }) }
  function tray(item) {
    if (asleep && item) send({ "do": ["tray", String(item.id || ""), String(item.title || "")] })
  }

  readonly property var overview: shell ? shell.firstPartyServiceFor("reynard.overview") : null
  readonly property var scatter: shell ? shell.firstPartyServiceFor("reynard.scatter") : null
  readonly property var lock: shell ? shell.firstPartyServiceFor("reynard.lock") : null
  // Both show windows as they are now.
  readonly property bool looking: !!overview && overview.shown === true || !!scatter && scatter.shown === true
  onLookingChanged: tellLooking()
  function tellLooking() { if (helper.connected) send({ "do": ["looking", looking ? "on" : "off"] }) }
  // Hyprland says nothing when the screen is locked.
  readonly property bool locked: !!lock && lock.sessionLocked === true
  onLockedChanged: if (helper.connected) send({ "do": ["look"] })

  Connections {
    target: root.shell ? root.shell.appLibrary : null
    ignoreUnknownSignals: true
    function onLaunched(id) { root.touch(id) }
  }
  Connections {
    target: root.shell ? root.shell.firstPartyServiceFor("reynard.media") : null
    ignoreUnknownSignals: true
    function onActed() { if (root.asleep) root.send({ "do": ["media"] }) }
  }
  Connections {
    target: root.shell ? root.shell.firstPartyServiceFor("reynard.notifications") : null
    ignoreUnknownSignals: true
    function onAnswered(pid, app) { root.touch(pid > 0 ? "pid:" + pid : app) }
  }

  ShellIpc {
    target: "backstage"
    function refresh(): void { root.refresh() }
    function isOn(): string { return root.on ? "on" : "off" }
    function run(command: string): void { root.act(command.split(" ")) }
  }
}
