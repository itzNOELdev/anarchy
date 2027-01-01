pragma Singleton

pragma ComponentBehavior: Bound
import QtQuick

// What can be clicked in the see-through layers that always lie over the
// windows. Hyprland tells only how large a whole layer is.
QtObject {
  property var layers: []

  // items() gives what the layer's mask holds now, with null for what it leaves out.
  function add(window, namespace, items) {
    layers = layers.concat([{ window: window, namespace: namespace, items: items }])
  }

  function remove(window) {
    layers = layers.filter(layer => layer.window !== window)
  }

  // Each layer's areas, as [x, y, width, height] in the layer.
  function all() {
    return layers.filter(layer => layer.window.screen).map(layer => ({
      monitor: String(layer.window.screen.name),
      namespace: layer.namespace,
      areas: layer.items().filter(item => item).map(item => {
        var area = item.mapToItem(null, 0, 0, item.width, item.height)
        return [Math.floor(area.x), Math.floor(area.y), Math.ceil(area.width) + 1, Math.ceil(area.height) + 1]
      })
    }))
  }
}
