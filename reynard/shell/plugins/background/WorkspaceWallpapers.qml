pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import qs.Commons

// The wallpapers of the workspaces given one of their own, over the usual one.
// Each picture stays loaded, once however many workspaces share it, so switching
// to its workspace shows it at once; without any, this is an empty item. One that
// can't be read leaves the usual wallpaper.
Item {
  id: root

  required property var screen
  // Workspace number (1-10) -> image, from shell.json.
  property var wallpapers: ({})
  // Whether this item's window is the one showing: only that one loads them.
  property bool active: true
  // As text, which stays equal through every other change of shell.json, so
  // those don't load the pictures again.
  readonly property string paths: active ? JSON.stringify(Object.values(wallpapers).filter((path, index, all) => all.indexOf(path) === index)) : "[]"

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property int workspace: {
    var active = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0
    return active > 0 ? (active - 1) % 10 + 1 : 0
  }

  Repeater {
    model: JSON.parse(root.paths)

    Image {
      required property string modelData
      anchors.fill: parent
      visible: modelData === root.wallpapers[root.workspace] && status === Image.Ready
      source: root.width > 0 ? Util.fileUrl(modelData) : ""
      sourceSize.width: Math.ceil(root.width * Screen.devicePixelRatio)
      sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      retainWhileLoading: true
    }
  }
}
