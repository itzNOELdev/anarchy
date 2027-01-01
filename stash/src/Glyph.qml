import QtQuick
import QtQuick.Shapes
import QtQuick.Window

// Toolbar and symbolic icons share a 24-unit grid. Files and places can
// use layered Papercraft artwork or the corresponding native theme icon.
// Plugins can supply their own tinted SVG.
Item {
    id: glyph

    property string name: "file"
    property color color: theme.foreground
    property bool folder: name === "folder"
    property string mime
    property string kind
    readonly property bool document: !folder && mime.length > 0 && kind !== "item"
    readonly property string nativeName: {
        if (!theme.iconRevision || picture || localImage || theme.iconStyle === "symbolic" || kind === "item")
            return ""
        return theme.nativeIcon(name, mime, folder)
    }
    readonly property bool paper: !nativeName && theme.iconStyle === "papercraft" && (folder || document) && !picture && !localImage
    readonly property color tint: folder ? theme.accent
        : kind === "pdf" ? theme.red
        : kind === "code" || kind === "image" || kind === "database" ? theme.cyan
        : kind === "video" || kind === "presentation" ? theme.orange
        : kind === "font" || kind === "audio" ? theme.magenta
        : kind === "archive" || kind === "package" ? theme.yellow
        : kind === "spreadsheet" || kind === "executable" ? theme.green : theme.blue
    readonly property string mark: {
        if (folder) {
            switch (name) {
            case "downloads": return "M12 13V18M9 15.5L12 18.5L15 15.5"
            case "pictures": return "M7 18L11 14L14 17L16 15L18 18"
            case "music": return "M10 18V14L15 13V17M8 18H10M13 17H15"
            case "videos": return "M10 13L15 16L10 19Z"
            case "documents": return "M8 14H16M8 17.5H14"
            default: return "M4 18H9"
            }
        }
        switch (name) {
        case "code": return "M11 11L8.5 14L11 17M15 11L17.5 14L15 17"
        case "pictures": return "M9 17L12 12L15 16L17 14"
        case "videos": return "M11 10L17 14L11 18Z"
        case "music": return "M12 17V11L17 10V16M10 17H12M15 16H17"
        case "spreadsheet": return "M9 10H17V18H9ZM9 14H17M13 10V18"
        case "archive": return "M11 9H13V12H15V15H13V18H11"
        case "font": return "M9 18L13 10L17 18M11 15H15"
        case "presentation": return "M9 10H17V16H9ZM13 16V19"
        case "executable": return "M9 11L12 14L9 17M14 17H17"
        case "package": return "M9 12L13 10L17 12V17L13 19L9 17ZM9 12L13 14L17 12M13 14V19"
        case "database": return "M9 11Q13 8 17 11V17Q13 20 9 17ZM9 11Q13 14 17 11M9 14Q13 17 17 14"
        case "disc": return circle(13, 14, 4) + circle(13, 14, 0.5)
        default: return "M10 10H17M10 14H17M10 18H14"
        }
    }
    property real size: 18
    property real stroke: 1.6
    // UI glyphs follow the desktop text size; icons inside a pre-scaled art
    // box (such as grid tiles) or fixed hero previews opt out to avoid
    // scaling twice.
    property bool scaled: true
    readonly property real effectiveSize: scaled ? Math.round(size * theme.textScale) : size
    readonly property bool localImage: name.startsWith("/") && (name.endsWith(".svg") || name.endsWith(".png") || name.endsWith(".webp"))
    readonly property bool picture: !localImage && name.endsWith(".svg")

    implicitWidth: effectiveSize
    implicitHeight: effectiveSize

    function circle(cx, cy, r) {
        return "M" + (cx - r) + " " + cy + "a" + r + " " + r + " 0 1 0 " + (2 * r) + " 0a" + r + " " + r + " 0 1 0 " + (-2 * r) + " 0"
    }

    // On themes that round windows, the icons' boxes round too.
    readonly property real r: theme.radius > 0 ? 2 : 0

    // A rectangle as a path, its corners rounded by `rad` (quadratic curves,
    // which the curve renderer draws natively).
    function box(x, y, w, h, rad) {
        if (rad <= 0)
            return "M" + x + " " + y + "h" + w + "v" + h + "h" + (-w) + "z"
        const x2 = x + w, y2 = y + h
        return "M" + (x + rad) + " " + y + "H" + (x2 - rad) + "Q" + x2 + " " + y + " " + x2 + " " + (y + rad)
             + "V" + (y2 - rad) + "Q" + x2 + " " + y2 + " " + (x2 - rad) + " " + y2
             + "H" + (x + rad) + "Q" + x + " " + y2 + " " + x + " " + (y2 - rad)
             + "V" + (y + rad) + "Q" + x + " " + y + " " + (x + rad) + " " + y + "Z"
    }
    // A page with a folded corner, rounded like the boxes.
    function page() {
        if (r <= 0)
            return "M6 3h8l4 4v14H6zM14 3v4h4"
        return "M8 3H14L18 7V19Q18 21 16 21H8Q6 21 6 19V5Q6 3 8 3ZM14 3v4h4"
    }
    function folderBox() {
        if (r <= 0)
            return "M3 6h7l2 2h9v11H3z"
        return "M3 8Q3 6 5 6H10L12 8H19Q21 8 21 10V17Q21 19 19 19H5Q3 19 3 17Z"
    }

    // Glyphs come with every row, tile and menu entry, so only the drawing
    // for this name is built. Any other name, "file" among them, is a page.
    readonly property string path: {
        switch (name) {
        case "documents": return page() + "M9 12h6M9 16h6"
        case "downloads": return "M12 4v11M7 10l5 5 5-5M4 20h16"
        case "pictures": return box(3, 5, 18, 14, r) + "M3 16l5-5 4 4 3-3 6 6" + circle(16, 9, 1.5)
        case "music": return "M9 17V5l11-2v12" + circle(6.5, 17, 2.5) + circle(17.5, 15, 2.5)
        case "videos": return box(3, 5, 18, 14, r) + "M10 9v6l5-3z"
        case "archive": return box(3, 4, 18, 16, r) + "M3 9h18M12 9v8M9.5 12h2.5M12 15h2.5"
        case "disc": return circle(12, 12, 9) + circle(12, 12, 2.5) + "M6.7 10.6A5.5 5.5 0 0 1 10.6 6.7M17.3 13.4A5.5 5.5 0 0 1 13.4 17.3"
        case "code": return "M8 8l-4 4 4 4M16 8l4 4-4 4M13.5 6l-3 12"
        case "spreadsheet": return box(3, 4, 18, 16, r) + "M3 9.5h18M3 14.5h18M9 9.5v10.5M15 9.5v10.5"
        case "presentation": return box(3, 4, 18, 12, r) + "M12 16v3M8 21l4-2 4 2M7.5 13v-2M12 13v-5M16.5 13v-3.5"
        case "font": return "M5.5 20L12 4l6.5 16M7.5 15h9M4 20h3.5M16.5 20h3.5"
        case "database": return "M4.5 6.5a7.5 2.5 0 1 0 15 0a7.5 2.5 0 1 0 -15 0M4.5 6.5v11M19.5 6.5v11M4.5 12a7.5 2.5 0 0 0 15 0M4.5 17.5a7.5 2.5 0 0 0 15 0"
        case "package": return "M12 3l8 4.5v9L12 21l-8-4.5v-9zM12 12l8-4.5M12 12v9M12 12L4 7.5"
        case "executable": return box(3, 4, 18, 16, r) + "M7 10l3 2.5L7 15M12 15h5"
        case "recent": return circle(12, 12, 9) + "M12 7v5l3 2"
        case "trash": return "M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"
        case "drive": return box(3, 6, 18, 12, r) + "M7 14h2"
        case "eject": return "M12 5l7 8H5zM5 18h14"
        case "mount": return "M12 14l7-8H5zM5 18h14"
        case "peer": return box(4, 4, 16, 11, r) + "M9 20h6M12 15v5"
        // Machines joined to one another: a network of them.
        case "tailnet": return circle(12, 5, 2.5) + circle(5, 18, 2.5) + circle(19, 18, 2.5) + "M10.8 7.2L6.2 15.8M13.2 7.2l4.6 8.6M7.5 18h9"
        case "folder": return folderBox()
        case "search": return circle(10, 10, 6.5) + "M15 15l6 6"
        case "palette": return circle(12, 12, 9) + circle(8, 10, 1) + circle(12, 7, 1) + circle(16, 10, 1) + "M8 15H16"
        case "back": return "M15 6l-6 6 6 6"
        case "forward": return "M9 6l6 6-6 6"
        case "filter": return "M4 5h16l-6 7v6l-4 2v-8z"
        case "grid": return box(4, 4, 6, 6, r / 2) + box(14, 4, 6, 6, r / 2) + box(4, 14, 6, 6, r / 2) + box(14, 14, 6, 6, r / 2)
        case "list": return "M4 6h16M4 12h16M4 18h16"
        case "columns": return box(3, 4, 18, 16, r) + "M9 4v16M15 4v16"
        // One per sort order: a slim arrow on the left (down for the usual
        // direction, up for oldest first), and what it sorts by on the right,
        // kept apart so both read at toolbar size.
        case "sort-name": return "M6 4v16M3 17l3 3 3-3M12 11l3-7 3 7M13.2 8.4h3.6M12 14h6l-6 6h6"
        case "sort-kind": return "M6 4v16M3 17l3 3 3-3" + circle(16.5, 7.5, 3) + box(13.5, 14, 6, 6, r / 2)
        case "sort-newest": return "M6 4v16M3 17l3 3 3-3" + circle(16.5, 12, 5) + "M16.5 9v3.2l2.2 1.4"
        case "sort-oldest": return "M6 20V4M3 7l3-3 3 3" + circle(16.5, 12, 5) + "M16.5 9v3.2l2.2 1.4"
        case "sort-size": return "M6 4v16M3 17l3 3 3-3M12 6h9M12 12h6.5M12 18h4"
        case "play": return "M8 5v14l11-7z"
        case "pause": return "M8 5v14M16 5v14"
        case "open": return "M14 4h6v6M20 4l-9 9M18 14v6H4V6h6"
        case "audio": return "M4 10v4M8 7v10M12 4v16M16 8v8M20 11v2"
        case "check": return "M5 12l5 5 9-10"
        case "close": return "M6 6l12 12M18 6L6 18"
        case "add": return "M12 5v14M5 12h14"
        case "pin": return "M9 4h6l-1 6 3 3H7l3-3-1-6zM12 13v7"
        case "warning": return "M12 4l9 16H3zM12 10v4M12 17h0.01"
        case "home": return "M4 11l8-7 8 7M6 10v10h12V10M10 20v-5h4v5"
        case "network": return "M4 6h16v8H4zM8 18h8M12 14v4"
        case "swap": return "M7 7h12l-3-3M17 17H5l3 3"
        case "lock": return box(6, 11, 12, 9, r) + "M8 11V8a4 4 0 0 1 8 0v3"
        case "rows": return box(3, 4, 18, 16, r) + "M3 12h18"
        case "compare": return box(3, 4, 8, 16, r) + box(13, 4, 8, 16, r)
        default: return page()
        }
    }

    Loader {
        anchors.fill: parent
        active: glyph.localImage
        sourceComponent: Image {
            source: "file://" + glyph.name
            fillMode: Image.PreserveAspectFit
            sourceSize: Qt.size(glyph.effectiveSize * Screen.devicePixelRatio, glyph.effectiveSize * Screen.devicePixelRatio)
        }
    }
    Loader {
        anchors.fill: parent
        active: glyph.picture
        sourceComponent: Image {
            source: "image://plugin-icon/" + String(glyph.color).slice(-6) + "/" + encodeURIComponent(glyph.name)
            sourceSize: Qt.size(glyph.effectiveSize * Screen.devicePixelRatio, glyph.effectiveSize * Screen.devicePixelRatio)
        }
    }

    Loader {
        anchors.fill: parent
        active: glyph.paper || glyph.nativeName !== ""
        sourceComponent: glyph.paper ? paperArt : renderedArt
    }
    Component {
        id: renderedArt
        Image {
            source: glyph.nativeName
            sourceSize: Qt.size(glyph.effectiveSize * Screen.devicePixelRatio, glyph.effectiveSize * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectFit
        }
    }
    Component {
        id: paperArt
        PaperIcon { folder: glyph.folder; mark: glyph.mark; tint: glyph.tint }
    }
    // Solid toolbar silhouettes in Papercraft. The thin variant remains
    // available for Symbolic and for unrecognized actions.
    readonly property string solid: {
        if (theme.iconStyle !== "papercraft" || paper || picture) return ""
        switch (name) {
        case "back": return "M15 2L5 12L15 22L18 19L11 12L18 5Z"
        case "forward": return "M9 2L19 12L9 22L6 19L13 12L6 5Z"
        case "grid": return "M2 2H11V11H2ZM13 2H22V11H13ZM2 13H11V22H2ZM13 13H22V22H13Z"
        case "columns": return "M2 3H7V21H2ZM9 3H15V21H9ZM17 3H22V21H17Z"
        case "list": return "M2 3H6V7H2ZM8 3H22V7H8ZM2 10H6V14H2ZM8 10H22V14H8ZM2 17H6V21H2ZM8 17H22V21H8Z"
        case "filter": return "M2 3H22L14 13V20L10 22V13Z"
        case "play": return "M6 3V21L21 12Z"
        case "trash": return "M3 5H9V2H15V5H21V7H3ZM5 9H19L18 22H6ZM9 11V19H11V11ZM13 11V19H15V11Z"
        case "drive": return "M2 5H22V19H2ZM5 13V16H9V13Z"
        case "recent": return circle(12, 12, 10) + "M11 5V13L16 16L17 14L13 11V5Z"
        default: return ""
        }
    }
    Shape {
        anchors.fill: parent
        visible: !glyph.picture && !glyph.localImage && !glyph.paper && glyph.nativeName === ""
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: glyph.color
            fillColor: glyph.solid ? glyph.color : "transparent"
            strokeWidth: glyph.solid ? -1 : glyph.stroke
            capStyle: theme.radius > 0 ? ShapePath.RoundCap : ShapePath.SquareCap
            joinStyle: theme.radius > 0 ? ShapePath.RoundJoin : ShapePath.MiterJoin
            scale: Qt.size(glyph.effectiveSize / 24, glyph.effectiveSize / 24)
            PathSvg { path: glyph.solid || (glyph.paper || glyph.picture || glyph.nativeName ? "" : glyph.path) }
        }
    }
}
