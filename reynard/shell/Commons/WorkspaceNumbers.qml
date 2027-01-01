pragma Singleton

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// The number a workspace goes by, which isn't Hyprland's own with several monitors:
// 1-10 on each of them, counted on from one to the next, or one set for all
// (default/hypr/monitor-workspaces.lua, which keeps the file this reads).
Singleton {
  id: root

  readonly property int slots: 10
  // "own", "counted" or "shared".
  property string style: "own"
  // Block of ten -> what its numbers begin after.
  property var offsets: ({})
  // Number -> the connector it is tied to, with one set for all. Empty while that
  // monitor is away.
  property var tied: ({})

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function label(id) {
    if (root.style === "shared") return id
    var offset = root.style === "counted" ? root.offsets[Math.floor((id - 1) / root.slots)] : 0
    return (offset || 0) + root.slotOf(id)
  }

  function read(text) {
    var lines = String(text || "").split("\n")
    var offsets = {}, tied = {}
    for (let i = 1; i < lines.length; i++) {
      const fields = lines[i].split("\t")
      if (fields[0] === "tied") tied[fields[1]] = fields[2] || ""
      else if (fields.length === 2) offsets[fields[0]] = Number(fields[1])
    }
    root.offsets = offsets
    root.tied = tied
    root.style = lines[0] === "counted" || lines[0] === "shared" ? lines[0] : "own"
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/reynard/monitors/labels"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.read(text())
    onLoadFailed: root.read("")
  }
}
