pragma ComponentBehavior: Bound
import QtQuick
import qs.Ui
import qs.Commons
import "../../jill/Figure.js" as Drawing

// Jill, curled up. A click opens her card.
BarWidget {
  id: root
  moduleName: "reynard.jill-button"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: I18n.t("jill.name")
    iconComponent: Item {
      width: Style.bar.iconSize
      height: width
      Canvas {
        // The screen's own pixels, shrunk back, as in jill/Figure.qml.
        readonly property real ratio: Window.window ? Window.window.devicePixelRatio : Screen.devicePixelRatio
        property color ink: button.foreground
        width: Math.round(parent.width * ratio)
        height: width
        scale: 1 / ratio
        transformOrigin: Item.TopLeft
        onInkChanged: requestPaint()
        onPaint: {
          var ctx = getContext("2d")
          ctx.reset()
          // The ring fills the square, a little higher than the full figure.
          ctx.scale(width / 440, height / 440)
          ctx.translate(-22, -22)
          Drawing.mark(ctx, ink)
        }
      }
    }
    onPressed: function(b) {
      if (root.bar && root.bar.shell) root.bar.shell.summon("reynard.jill", '{"toggle":true}')
    }
  }
}
