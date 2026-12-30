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

  // A helper that is only being tried looks after another slice, and has a place of its own.
  readonly property string slice: Quickshell.env("ANARCHY_BACKSTAGE_SLICE") || ""
  readonly property string path: Quickshell.env("XDG_RUNTIME_DIR") + "/anarchy-backstage" + (slice ? "-" + slice.split("/").pop() : "") + "/socket"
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

  // One command, in the words of `anarchy backstage`.
  function act(words) {
    problem = ""
    send({ "do": words })
  }

  // For the dock, which knows an app by its windows.
  function levelOf(addresses) { return Model.levelOf(brief, addresses) }
  function alwaysFull(addresses) { return Model.alwaysFull(brief, addresses) }
  function actOn(word, addresses) {
    for (var one of addresses) act([word, "0x" + String(one).replace(/^0x/, "")])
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
          var answer = JSON.parse(line)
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
      } else root.lost()
    }
    onError: Qt.callLater(root.lost)
  }

  ShellIpc {
    target: "backstage"
    function refresh(): void { root.refresh() }
    function isOn(): string { return root.on ? "on" : "off" }
    function run(command: string): void { root.act(command.split(" ")) }
  }
}
