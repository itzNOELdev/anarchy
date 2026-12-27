import QtQuick
import Quickshell.Hyprland
import qs.Commons

// The wallpapers of the workspaces given one of their own, over the usual one.
// Each stays loaded, so switching to its workspace shows it at once; without
// any, this is an empty item. One that can't be read leaves the usual wallpaper.
Item {
  id: root

  required property var screen
  // Workspace number (1-10) -> image, from shell.json.
  property var wallpapers: ({})

  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property int workspace: {
    var active = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0
    return active > 0 ? (active - 1) % 10 + 1 : 0
  }

  Repeater {
    model: Object.keys(root.wallpapers)

    Image {
      required property string modelData
      anchors.fill: parent
      visible: Number(modelData) === root.workspace && status === Image.Ready
      source: root.width > 0 ? Util.fileUrl(root.wallpapers[modelData]) : ""
      sourceSize.width: Math.ceil(root.width * Screen.devicePixelRatio)
      sourceSize.height: Math.ceil(root.height * Screen.devicePixelRatio)
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      retainWhileLoading: true
    }
  }
}
