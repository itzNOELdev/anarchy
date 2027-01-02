pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.Ui

// Optional, event-driven Stash Shelf bar indicator and drop target (Phase 17.1).
// Subscribes to org.reynard.stash.Shelf Changed signals through one long-lived
// dbus-monitor stream (zero polling, zero idle spawns, never starts Stash to
// display an empty badge).
BarWidget {
  id: root
  moduleName: "reynard.stashShelf"

  property int count: 0
  property int pinnedCount: 0
  property bool expectingFirstInt: false
  property bool stashRunning: false

  present: root.count > 0 || dropArea.containsDrag
  arrival.button: button
  implicitWidth: arrival.implicitWidth
  implicitHeight: arrival.implicitHeight

  function openShelf() {
    if (root.bar)
      root.bar.run("busctl --user call org.freedesktop.FileManager1 /org/reynard/stash/Shelf org.reynard.stash.Shelf OpenShelf")
  }

  function clearUnpinned() {
    if (root.bar)
      root.bar.run("busctl --user call org.freedesktop.FileManager1 /org/reynard/stash/Shelf org.reynard.stash.Shelf ClearUnpinned")
  }

  function addDroppedUrls(urls) {
    if (!root.bar || !urls || urls.length === 0)
      return
    const args = ["busctl", "--user", "call", "org.freedesktop.FileManager1",
                  "/org/reynard/stash/Shelf", "org.reynard.stash.Shelf", "AddPaths", "as",
                  String(urls.length)]
    for (let i = 0; i < urls.length; ++i) {
      const s = urls[i].toString()
      if (s.startsWith("file://"))
        args.push(decodeURIComponent(s.slice(7)))
    }
    if (args.length <= 7)
      return
    args[6] = String(args.length - 7)
    addProc.command = args
    addProc.running = true
  }

  Process { id: addProc }

  // Event-driven listener on Stash's Shelf Changed(int count, int pinnedCount)
  // signal and bus owner disappearance (resets badge cleanly if Stash exits).
  Process {
    id: shelfWatch
    command: [
      "setpriv", "--pdeathsig", "TERM",
      "dbus-monitor", "--session",
      "type='signal',interface='org.reynard.stash.Shelf',member='Changed'",
      "type='signal',sender='org.freedesktop.DBus',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.FileManager1'"
    ]
    running: true
    stdout: SplitParser {
      onRead: data => {
        const line = String(data).trim()
        if (line.indexOf("member=Changed") !== -1) {
          root.expectingFirstInt = true
          root.stashRunning = true
        } else if (root.expectingFirstInt && line.indexOf("int32 ") === 0) {
          const parsed = parseInt(line.slice(6), 10)
          if (!isNaN(parsed))
            root.count = Math.max(0, parsed)
          root.expectingFirstInt = false
        } else if (line.indexOf("member=NameOwnerChanged") !== -1) {
          root.count = 0
          root.pinnedCount = 0
          root.expectingFirstInt = false
          root.stashRunning = false
        }
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: root.arrival
    arrival: root.arrival
    bar: root.bar
    text: root.count > 0 ? ("󰉋 " + root.count) : "󰉋"
    active: dropArea.containsDrag
    tooltipText: root.count > 0
      ? ("Stash Shelf: " + root.count + " item(s) — click to open, middle-click to clear unpinned")
      : "Stash Shelf"
    onPressed: function(b) {
      if (b === Qt.MiddleButton)
        root.clearUnpinned()
      else
        root.openShelf()
    }
  }

  DropArea {
    id: dropArea
    anchors.fill: parent
    keys: ["text/uri-list"]
    onDropped: function(drop) {
      if (drop.hasUrls) {
        root.addDroppedUrls(drop.urls)
        drop.accept(Qt.LinkAction)
      }
    }
  }
}
