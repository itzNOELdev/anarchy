import QtQuick
import QtQuick.Shapes

// A page with a folded corner and a mark for its kind, for files in
// Papercraft. Folders come from the desktop's icon set.
Shape {
    id: paper
    required property string mark
    required property color tint
    readonly property color sheet: Qt.tint("#ffffff", Qt.alpha(tint, 0.18))
    readonly property color shadow: Qt.tint(tint, "#65000000")
    readonly property real unit: width / 24
    preferredRendererType: Shape.CurveRenderer

    component Cut: ShapePath {
        strokeWidth: -1
        strokeColor: "transparent"
        scale: Qt.size(paper.unit, paper.unit)
    }
    Cut {
        fillColor: paper.shadow
        PathSvg {
            path: "M4 2H14L20 8V23H4Z"
        }
    }
    Cut {
        fillColor: paper.sheet
        PathSvg {
            path: "M4 1H14L20 7V21.5H4Z"
        }
    }
    Cut {
        fillColor: paper.tint
        PathSvg {
            path: "M14 1L20 7H14ZM4 8H7V21.5H4Z"
        }
    }
    Cut {
        fillColor: "transparent"
        strokeColor: "#24242a"
        strokeWidth: Math.max(1, 1.5 * paper.unit)
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathSvg { path: paper.mark }
    }
}
