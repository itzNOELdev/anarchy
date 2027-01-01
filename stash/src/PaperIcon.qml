import QtQuick
import QtQuick.Shapes

// A tab, a sheet and a pocket like the Papercraft Files launcher. The
// same 24-unit drawing is used in a row and at full size in a grid.
Shape {
    id: paper
    required property bool folder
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
            path: paper.folder ? "M1 5Q1 3 3 3H10L13 6H21Q23 6 23 8V20Q23 22 21 22H3Q1 22 1 20Z"
                               : "M4 2H14L20 8V23H4Z"
        }
    }
    Cut {
        fillColor: paper.sheet
        PathSvg {
            path: paper.folder ? "M3 8H21V18H3Z" : "M4 1H14L20 7V21.5H4Z"
        }
    }
    Cut {
        fillColor: paper.tint
        PathSvg {
            path: paper.folder ? "M1 11H23V19Q23 21 21 21H3Q1 21 1 19Z"
                               : "M14 1L20 7H14ZM4 8H7V21.5H4Z"
        }
    }
    Cut {
        fillColor: "transparent"
        strokeColor: paper.folder ? theme.accentForeground : "#24242a"
        strokeWidth: Math.max(1, 1.5 * paper.unit)
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin
        PathSvg { path: paper.mark }
    }
}
