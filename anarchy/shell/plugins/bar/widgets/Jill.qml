import QtQuick
import qs.Ui
import qs.Commons
import "../../jill/Figure.js" as Drawing

// Jill, curled up. A click opens her card.
BarWidget {
  id: root
  moduleName: "anarchy.jill-button"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: I18n.t("jill.name")
    iconComponent: Canvas {
      id: icon
      property color ink: button.foreground
      width: Style.bar.iconSize
      height: width
      canvasSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
      onInkChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        // The ring fills the square, a little higher than the full figure.
        ctx.scale(width / 440, height / 440)
        ctx.translate(-22, -22)
        Drawing.mark(ctx, icon.ink)
      }
    }
    onPressed: function(b) {
      if (root.bar && root.bar.shell) root.bar.shell.summon("anarchy.jill", '{"toggle":true}')
    }
  }
}
