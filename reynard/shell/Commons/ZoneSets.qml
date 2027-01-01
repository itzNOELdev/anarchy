pragma Singleton

pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// The sets of areas for the Zones layout: the ready-made ones and then your own,
// in the order default/hypr/zones.lua has them.
QtObject {
  id: root

  // Each has a name, its areas as text, what it is for, and whether it is yours.
  property var all: []

  function reload() {
    var taken = ({})
    var sets = []
    ;[ready, own].forEach(function(file) {
      file.reload()
      file.waitForJob()
      String(file.text() || "").split("\n").forEach(function(line) {
        var part = line.split("|")
        var key = part[0].toLowerCase()
        if (part.length < 2 || taken[key]) return
        taken[key] = true
        sets.push({ key: key, name: part[0], areas: part[1], about: part[2] || "", own: file === own })
      })
    })
    root.all = sets
  }

  property FileView ready: FileView {
    path: Quickshell.env("REYNARD_PATH") + "/default/reynard/zones"
    blockLoading: true
  }
  property FileView own: FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/reynard/zones"
    blockLoading: true
    printErrors: false
  }
}
