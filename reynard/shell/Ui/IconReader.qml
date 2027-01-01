pragma ComponentBehavior: Bound
import QtQuick

// Reads an icon's pixels for services/IconMatch, which has no window to do it
// in. A canvas is the one way QML gets at them; it draws nothing.
Canvas {
  id: root

  property var matcher: null
  property string source: ""
  property string asked: ""

  readonly property int side: 64

  width: 1
  height: 1
  opacity: 0
  renderTarget: Canvas.Image
  renderStrategy: Canvas.Immediate

  function start() {
    if (!available || !matcher || source === "" || asked === source) return
    asked = source
    if (isImageLoaded(source) || isImageError(source)) finish()
    else loadImage(source, Qt.size(side, side))
  }

  function finish() {
    var read = asked
    var image = isImageError(read) ? null : getContext("2d").createImageData(read)
    var pixels = null
    if (image && image.width > 0 && image.width <= side && image.height > 0 && image.height <= side) {
      const data = image.data
      pixels = data
      // One that isn't square keeps its proportions, centered.
      if (image.width < side || image.height < side) pixels = new Uint8Array(side * side * 4)
      const left = Math.floor((side - image.width) / 2), top = Math.floor((side - image.height) / 2)
      for (let y = 0; pixels !== data && y < image.height; y++) {
        let to = ((top + y) * side + left) * 4
        for (let from = y * image.width * 4, end = from + image.width * 4; from < end; from++) pixels[to++] = data[from]
      }
    }
    unloadImage(read)
    matcher.study(read, pixels)
  }

  onAvailableChanged: start()
  onSourceChanged: start()
  onImageLoaded: if (asked !== "" && matcher && !matcher.known(asked) && (isImageLoaded(asked) || isImageError(asked))) finish()
}
