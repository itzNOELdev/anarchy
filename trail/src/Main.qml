import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import Trail

ApplicationWindow {
    id: win
    width: 1120
    height: 760
    minimumWidth: 380
    minimumHeight: 320
    visible: true
    title: chapter ? qsTr("%1 - Anarchy Manual").arg(chapter.title) : qsTr("Anarchy Manual")
    color: theme.background
    font.family: theme.fontFamily
    font.pixelSize: theme.textSize + 1

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property var chapter: backend.chapters[backend.current]
    // The page's own text size; headings and code are drawn from it.
    readonly property int textSize: Math.round((theme.textSize + 2) * zoom)
    property real zoom: 1
    // The words searched for, marked on the page a result opened.
    property var marked: []
    // The page's parts, and which of them is being read.
    readonly property var headings: chapter?.parts ?? []
    property string part: ""
    readonly property color faint: Qt.alpha(theme.foreground, 0.05)
    readonly property color line: Qt.alpha(theme.foreground, 0.14)
    readonly property color quiet: Qt.alpha(theme.foreground, 0.68)

    // A tiled window can be too narrow for both; the chapters then slide over
    // the page when asked for.
    readonly property bool narrow: width < 60 * theme.textSize
    property bool chaptersWanted: false
    property bool chaptersHidden: false
    readonly property bool chaptersShown: narrow ? chaptersWanted : !chaptersHidden
    readonly property bool searching: backend.query.trim() !== ""
    readonly property bool typing: field.activeFocus

    // The shell's own motion (Style.qml): out of the way, and off with it.
    readonly property var easeOut: [0.23, 1, 0.32, 1, 1, 1]
    // How long dialogs and menus take to open and close, and the size they
    // grow from, the same as in the shell and every Anarchy app.
    readonly property int openDuration: theme.openDuration
    readonly property int closeDuration: theme.closeDuration
    readonly property real closedScale: theme.closedScale

    function duration(ms) {
        return theme.reduceMotion ? 0 : ms
    }

    // How large a picture between words is.
    readonly property int symbol: Math.round(textSize * 1.5)

    // Colors the html the backend makes, so a theme switch recolors the page.
    function styled(html) {
        if (marked.length > 0) {
            const words = marked.map(word => word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")
                .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")).join("|")
            // Whole tags and entities are stepped over, so only words are marked.
            html = html.replace(new RegExp("<[^>]*>|(" + words + ")|&\\w+;", "gi"),
                                (all, word) => word ? "<mark>" + word + "</mark>" : all)
        }
        return html.replace(/<code>/g, "<font color=\"" + theme.colors.green + "\">").replace(/<\/code>/g, "</font>")
            .replace(/(<a [^>]*>)/g, "$1<font color=\"" + theme.accent + "\">").replace(/<\/a>/g, "</font></a>")
            .replace(/<img src="/g, "<img align=\"middle\" width=\"" + symbol + "\" height=\"" + symbol + "\" src=\"" + pictures.base)
            .replace(/<mark>/g, "<b><font color=\"" + theme.accent + "\">").replace(/<\/mark>/g, "</font></b>")
    }

    function toggleChapters() {
        if (narrow)
            chaptersWanted = !chaptersWanted
        else
            chaptersHidden = !chaptersHidden
    }
    function search() {
        if (!chaptersShown)
            toggleChapters()
        field.forceActiveFocus()
        field.selectAll()
    }
    function leaveSearch() {
        field.clear()
        marked = []
        chaptersWanted = false
        flick.forceActiveFocus()
    }
    function choose(result) {
        if (!result)
            return
        chaptersWanted = false
        marked = backend.query.trim().split(/\s+/)
        backend.show(result.chapter, result.anchor)
        flick.forceActiveFocus()
    }
    function openChapter(index) {
        if (index < 0 || index >= backend.chapters.length)
            return
        chaptersWanted = false
        marked = []
        backend.show(index)
        flick.forceActiveFocus()
    }
    // Most of a screen, so the last lines stay in sight.
    function turn(direction) {
        scroller.by(direction * flick.height * 0.85)
    }
    // The mouse's side buttons call these (sidebuttons.h).
    function back() {
        backend.back()
    }
    function forward() {
        backend.forward()
    }

    Component.onCompleted: flick.forceActiveFocus()

    Shortcut { sequence: "Down"; enabled: !win.typing; onActivated: scroller.by(90) }
    Shortcut { sequence: "J"; enabled: !win.typing; onActivated: scroller.by(90) }
    Shortcut { sequence: "Up"; enabled: !win.typing; onActivated: scroller.by(-90) }
    Shortcut { sequence: "K"; enabled: !win.typing; onActivated: scroller.by(-90) }
    Shortcut { sequence: "Space"; enabled: !win.typing; onActivated: win.turn(1) }
    Shortcut { sequence: "PgDown"; onActivated: win.turn(1) }
    Shortcut { sequence: "Shift+Space"; enabled: !win.typing; onActivated: win.turn(-1) }
    Shortcut { sequence: "PgUp"; onActivated: win.turn(-1) }
    Shortcut { sequence: "Home"; enabled: !win.typing; onActivated: scroller.jump(0) }
    Shortcut { sequence: "End"; enabled: !win.typing; onActivated: scroller.jump(flick.contentHeight) }
    Shortcut { sequence: "Right"; enabled: !win.typing; onActivated: win.openChapter(backend.current + 1) }
    Shortcut { sequence: "N"; enabled: !win.typing; onActivated: win.openChapter(backend.current + 1) }
    Shortcut { sequence: "Left"; enabled: !win.typing; onActivated: win.openChapter(backend.current - 1) }
    Shortcut { sequence: "P"; enabled: !win.typing; onActivated: win.openChapter(backend.current - 1) }
    Shortcut { sequence: "Alt+Left"; onActivated: backend.back() }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: backend.forward() }
    Shortcut { sequence: "/"; enabled: !win.typing; onActivated: win.search() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.search() }
    Shortcut { sequence: "B"; enabled: !win.typing; onActivated: win.toggleChapters() }
    Shortcut { sequence: "Escape"; onActivated: win.leaveSearch() }
    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "F1"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "Ctrl+W"; onActivated: Qt.quit() }
    Shortcut { sequences: ["Ctrl+=", "Ctrl++"]; onActivated: win.zoom = Math.min(2, win.zoom + 0.1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: win.zoom = Math.max(0.7, win.zoom - 0.1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: win.zoom = 1 }

    Connections {
        target: backend
        function onPageChanged() { pageFade.restart() }
        function onArrived(anchor, position) {
            column.forceLayout()
            let y = position
            if (anchor !== "")
                y = blocks.positionOf(anchor)
            place.laid = place.layout
            scroller.jump(y)
            place.keep()
            if (headings.some(heading => heading.anchor === anchor))
                part = anchor
            Qt.callLater(chapters.reveal)
            settled.restart()
        }
    }

    // The page.
    Flickable {
        id: flick
        objectName: "page"
        anchors.fill: parent
        anchors.leftMargin: win.chaptersShown && !win.narrow ? side.width : 0
        anchors.bottomMargin: footer.height
        clip: true
        // Dragging selects text; the wheel, a touchpad and touch still scroll.
        acceptedButtons: Qt.NoButton
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 2200
        maximumFlickVelocity: 7000
        contentWidth: width
        contentHeight: column.y + column.implicitHeight + 64
        onContentYChanged: {
            backend.position = contentY
            place.keep()
        }
        ScrollBar.vertical: ThinScrollBar {}

        Scroller { id: scroller; target: flick; duration: win.duration(140) }
        NumberAnimation {
            id: pageFade
            target: column
            property: "opacity"
            from: 0
            to: 1
            duration: win.duration(140)
            easing.type: Easing.OutCubic
        }

        // Which block is at the top, so that when the page is laid out again
        // (a resize, the chapters hidden, another text size) it still is.
        QtObject {
            id: place
            property int index: 0
            property real within: 0
            property bool restoring: false
            // The layout the place was taken in. While the page is changing to
            // another, it can be shorter for a moment and pull contentY up:
            // that is no place anyone went to.
            property string laid: ""
            readonly property string layout: column.width + " " + win.textSize

            function keep() {
                if (restoring || layout !== laid || blocks.count === 0)
                    return
                const y = flick.contentY - column.y
                let low = 0, high = blocks.count - 1
                while (low < high) {
                    const middle = Math.ceil((low + high) / 2)
                    if ((blocks.itemAt(middle)?.y ?? 0) <= y + 1)
                        low = middle
                    else
                        high = middle - 1
                }
                const block = blocks.itemAt(low)
                index = low
                within = block && block.height > 0 ? (y - block.y) / block.height : 0
                // At the end of the page, the last part is the one in view.
                const end = flick.contentY >= flick.contentHeight - flick.height - 2
                win.part = blocks.partAt(flick.contentY + flick.height * (end ? 1 : 0.3))
            }
            function restore() {
                laid = layout
                const block = blocks.itemAt(index)
                if (!block || flick.contentY <= 0)
                    return
                restoring = true
                flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height,
                                                      column.y + block.y + within * block.height))
                restoring = false
            }
        }

        Column {
            id: column
            readonly property int margin: win.narrow ? 20 : 32
            width: flick.width - 2 * margin
            x: margin
            y: win.narrow ? 24 : 32
            onPositioningComplete: place.restore()
            // Also when no block's height changed, and so none was moved.
            onWidthChanged: Qt.callLater(place.restore)

            Repeater {
                id: blocks
                objectName: "blocks"
                model: backend.page
                delegate: PageBlock {
                    required property var modelData
                    width: column.width
                    block: modelData
                    window: win
                }

                function positionOf(anchor) {
                    for (let i = 0; i < count; i++) {
                        const block = itemAt(i) as PageBlock
                        if (block?.anchor === anchor)
                            return column.y + block.y + Math.max(0, block.above - 24)
                    }
                    return 0
                }
                function partAt(y) {
                    let part = ""
                    for (const heading of win.headings) {
                        if (positionOf(heading.anchor) > y)
                            break
                        part = heading.anchor
                    }
                    return part
                }
            }
        }
    }

    // Always in reach: the chapters, and the ones before and after this.
    Rectangle {
        id: footer
        objectName: "footer"
        anchors.left: flick.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.round(theme.textSize * 3.2)
        visible: backend.error === ""
        color: Qt.tint(theme.background, win.faint)

        Rectangle { width: parent.width; height: 1; color: win.line }

        component FooterButton: AbstractButton {
            id: control
            property int align: Text.AlignHCenter
            Layout.fillHeight: true
            leftPadding: 12
            rightPadding: 12
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            opacity: enabled ? 1 : 0.4
            background: Rectangle {
                radius: theme.radius
                color: control.down || control.hovered ? win.line : win.faint
                Behavior on color { ColorAnimation { duration: win.duration(100) } }
            }
            contentItem: Label {
                text: control.text
                horizontalAlignment: control.align
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                color: control.hovered ? theme.foreground : win.quiet
            }
            HoverHandler { cursorShape: control.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
        }

        // The same on both sides of the middle, so nothing moves under the
        // pointer from one chapter to the next.
        RowLayout {
            anchors.fill: parent
            anchors.margins: 6
            anchors.topMargin: 7
            spacing: 6

            FooterButton {
                objectName: "chaptersButton"
                Layout.preferredWidth: height
                text: "☰"
                onClicked: win.toggleChapters()
                Accessible.name: qsTr("Chapters")
            }
            FooterButton {
                objectName: "previous"
                readonly property var target: backend.chapters[backend.current - 1]
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                align: Text.AlignLeft
                enabled: !!target
                text: target ? "← " + target.title : ""
                onClicked: win.openChapter(backend.current - 1)
            }
            Label {
                visible: !win.narrow
                Layout.preferredWidth: 6 * theme.textSize
                horizontalAlignment: Text.AlignHCenter
                text: (backend.current + 1) + " / " + backend.chapters.length
                font.pixelSize: theme.textSize
                color: win.quiet
            }
            FooterButton {
                objectName: "next"
                readonly property var target: backend.chapters[backend.current + 1]
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                align: Text.AlignRight
                enabled: !!target
                text: target ? target.title + " →" : ""
                onClicked: win.openChapter(backend.current + 1)
            }
            FooterButton {
                Layout.preferredWidth: height
                text: "?"
                onClicked: help.open()
                Accessible.name: qsTr("Shortcuts")
            }
        }
    }

    Label {
        anchors.centerIn: flick
        width: flick.width - 64
        visible: backend.error !== ""
        text: backend.error
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }

    MouseArea {
        anchors.fill: parent
        visible: opacity > 0
        enabled: win.narrow && win.chaptersShown
        opacity: enabled ? 1 : 0
        onClicked: win.chaptersWanted = false
        Behavior on opacity { NumberAnimation { duration: win.duration(win.chaptersShown ? win.openDuration : win.closeDuration); easing.type: Easing.OutCubic } }
        Rectangle { anchors.fill: parent; color: "#80000000" }
    }

    // The chapters, or what the search found.
    Rectangle {
        id: side
        objectName: "side"
        // It fades like the shell's panels, and takes no clicks on the way out.
        visible: opacity > 0
        enabled: win.chaptersShown
        opacity: win.chaptersShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: win.duration(win.chaptersShown ? win.openDuration : win.closeDuration); easing.type: Easing.OutCubic } }
        width: Math.min(25 * theme.textSize, win.width - 48)
        height: parent.height
        color: Qt.tint(theme.background, win.faint)

        Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: win.line }

        ColumnLayout {
            anchors.fill: parent
            anchors.rightMargin: 1
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                Layout.margins: 12
                implicitHeight: field.implicitHeight
                radius: theme.radius
                color: win.faint
                border.color: field.activeFocus ? theme.accent : win.line

                TextInput {
                    id: field
                    objectName: "search"
                    anchors.left: parent.left
                    anchors.right: parent.right
                    padding: 10
                    clip: true
                    color: theme.foreground
                    selectionColor: theme.accent
                    selectedTextColor: theme.accentForeground
                    font.family: theme.fontFamily
                    font.pixelSize: theme.textSize + 1
                    text: backend.query
                    onTextEdited: backend.query = text
                    onTextChanged: if (text === "") backend.query = ""
                    onAccepted: win.choose(backend.results[results.currentIndex])
                    Keys.onDownPressed: results.incrementCurrentIndex()
                    Keys.onUpPressed: results.decrementCurrentIndex()

                    Label {
                        anchors.fill: parent
                        anchors.margins: 10
                        visible: field.text === ""
                        text: qsTr("Search the manual  /")
                        color: win.quiet
                        elide: Text.ElideRight
                    }
                }
            }

            Flickable {
                id: chapters
                objectName: "chapters"
                visible: !win.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                contentWidth: width
                contentHeight: rows.implicitHeight + 12
                ScrollBar.vertical: ThinScrollBar {}
                Scroller { id: chaptersScroller; target: chapters; duration: win.duration(140) }

                // Glides just far enough to show the open chapter and its
                // parts, by where the rows will be once they have moved.
                function reveal() {
                    let top = 0
                    for (let i = 0; i < backend.current; i++)
                        top += entries.itemAt(i)?.restHeight ?? 0
                    const open = entries.itemAt(backend.current)
                    if (!open)
                        return
                    const bottom = top + open.restHeight + 12
                    if (top < contentY || open.restHeight > height)
                        chaptersScroller.by(top - contentY)
                    else if (bottom > contentY + height)
                        chaptersScroller.by(bottom - height - contentY)
                }
                // Once more when the parts are out: the list may have been too
                // short to go all the way.
                Timer { id: settled; interval: 170; onTriggered: chapters.reveal() }

                Column {
                    id: rows
                    width: parent.width

                    Repeater {
                        id: entries
                        model: backend.chapters
                        delegate: Column {
                            id: entry
                            required property var modelData
                            required property int index
                            readonly property bool here: index === backend.current
                            readonly property real restHeight: (section.visible ? section.height : 0) + row.height
                                                               + (here ? parts.implicitHeight : 0)
                            width: rows.width

                            Label {
                                id: section
                                visible: entry.modelData.first
                                width: parent.width
                                padding: 16
                                topPadding: 18
                                bottomPadding: 6
                                text: entry.modelData.section
                                font.pixelSize: theme.textSize
                                font.bold: true
                                color: win.quiet
                                elide: Text.ElideRight
                            }
                            ItemDelegate {
                                id: row
                                width: parent.width
                                height: Math.round(theme.textSize * 2.5)
                                leftPadding: 16
                                focusPolicy: Qt.NoFocus
                                onClicked: win.openChapter(entry.index)
                                background: Rectangle {
                                    color: entry.here ? Qt.alpha(theme.accent, 0.16)
                                         : row.hovered ? win.faint : Qt.alpha(theme.accent, 0)
                                    Behavior on color { ColorAnimation { duration: win.duration(140) } }
                                    Rectangle {
                                        width: 3
                                        height: parent.height
                                        color: theme.accent
                                        opacity: entry.here ? 1 : 0
                                        Behavior on opacity { NumberAnimation { duration: win.duration(140) } }
                                    }
                                }
                                contentItem: Label {
                                    text: entry.modelData.title
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                            }
                            // The open chapter's parts slide open under it and
                            // shut again, like the shell's custom DNS box. They
                            // have their full height throughout; this crops it.
                            Item {
                                objectName: "parts"
                                width: parent.width
                                clip: true
                                visible: height > 0
                                height: entry.here ? parts.implicitHeight : 0
                                opacity: entry.here ? 1 : 0
                                Behavior on height {
                                    NumberAnimation {
                                        duration: win.duration(140)
                                        easing.type: Easing.Bezier
                                        easing.bezierCurve: win.easeOut
                                    }
                                }
                                Behavior on opacity {
                                    NumberAnimation { duration: win.duration(140); easing.type: Easing.OutCubic }
                                }

                                Column {
                                    id: parts
                                    width: parent.width
                                    bottomPadding: entry.modelData.parts.length > 0 ? 6 : 0
                                    Repeater {
                                        model: entry.modelData.parts
                                        delegate: ItemDelegate {
                                            id: heading
                                            required property var modelData
                                            width: parts.width
                                            height: Math.round(theme.textSize * 2.1)
                                            leftPadding: 30
                                            focusPolicy: Qt.NoFocus
                                            onClicked: {
                                                win.chaptersWanted = false
                                                backend.show(entry.index, modelData.anchor)
                                                flick.forceActiveFocus()
                                            }
                                            background: Rectangle {
                                                color: heading.hovered ? win.faint : "transparent"
                                            }
                                            contentItem: Label {
                                                text: heading.modelData.title
                                                textFormat: Text.PlainText
                                                font.pixelSize: theme.textSize
                                                verticalAlignment: Text.AlignVCenter
                                                elide: Text.ElideRight
                                                color: entry.here && heading.modelData.anchor === win.part
                                                    ? theme.accent : win.quiet
                                                Behavior on color { ColorAnimation { duration: win.duration(140) } }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Label {
                visible: win.searching
                Layout.fillWidth: true
                leftPadding: 16
                bottomPadding: 6
                text: results.count > 0 ? qsTr("%Ln results", "", results.count) : qsTr("Nothing found")
                font.pixelSize: theme.textSize
                color: win.quiet
            }

            ListView {
                id: results
                objectName: "results"
                visible: win.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                bottomMargin: 12
                boundsBehavior: Flickable.StopAtBounds
                model: backend.results
                Scroller { target: results; duration: win.duration(140) }
                onModelChanged: currentIndex = count > 0 ? 0 : -1
                highlightMoveDuration: 0
                ScrollBar.vertical: ThinScrollBar {}
                delegate: ItemDelegate {
                    id: result
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    leftPadding: 16
                    rightPadding: 16
                    focusPolicy: Qt.NoFocus
                    onClicked: win.choose(modelData)
                    background: Rectangle {
                        color: result.ListView.isCurrentItem ? Qt.alpha(theme.accent, 0.16)
                             : result.hovered ? win.faint : "transparent"
                    }
                    contentItem: Column {
                        spacing: 3
                        Label {
                            width: parent.width
                            text: result.modelData.heading
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Label {
                            width: parent.width
                            visible: result.modelData.heading !== result.modelData.title
                            text: result.modelData.title
                            font.pixelSize: theme.textSize - 1
                            color: win.quiet
                            elide: Text.ElideRight
                        }
                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: win.styled(result.modelData.snippet)
                            textFormat: Text.StyledText
                            font.pixelSize: theme.textSize - 1
                            color: win.quiet
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: help
        objectName: "help"
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: win.duration(win.openDuration); easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: win.closedScale; to: 1; duration: win.duration(win.openDuration); easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: win.duration(win.closeDuration); easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; to: win.closedScale; duration: win.duration(win.closeDuration); easing.type: Easing.OutCubic }
        }
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        // Material's own veil is a pale one on a dark theme.
        Overlay.modal: Rectangle { color: "#80000000" }
        background: Rectangle {
            color: theme.background
            border.color: win.line
            radius: theme.radius
        }

        GridLayout {
            columns: 2
            columnSpacing: 24
            rowSpacing: 8

            Repeater {
                model: [
                    "/", qsTr("Search the manual"),
                    "↑ ↓", qsTr("Scroll"),
                    "Space", qsTr("Next screen, with Shift the one before"),
                    "← →", qsTr("Previous and next chapter"),
                    "Backspace", qsTr("Back to where you were"),
                    "Alt →", qsTr("Forward again"),
                    "Ctrl + -", qsTr("Bigger and smaller text, Ctrl 0 to reset"),
                    "Home End", qsTr("Top and bottom of the page"),
                    "B", qsTr("Show or hide the chapters"),
                    "?", qsTr("Show or hide these shortcuts"),
                    "Q", qsTr("Quit")
                ]
                delegate: Label {
                    required property string modelData
                    required property int index
                    Layout.maximumWidth: win.width * 0.55
                    text: modelData
                    wrapMode: Text.Wrap
                    font.bold: index % 2 === 0
                    color: index % 2 === 0 ? theme.accent : theme.foreground
                }
            }
        }
    }
}
