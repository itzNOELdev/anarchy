import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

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
    readonly property int textSize: theme.textSize + 2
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

    // Colors the html the backend makes, so a theme switch recolors the page.
    function styled(html) {
        return html.replace(/<code>/g, "<font color=\"" + theme.colors.green + "\">").replace(/<\/code>/g, "</font>")
            .replace(/(<a [^>]*>)/g, "$1<font color=\"" + theme.accent + "\">").replace(/<\/a>/g, "</font></a>")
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
        chaptersWanted = false
        flick.forceActiveFocus()
    }
    function choose(result) {
        if (!result)
            return
        chaptersWanted = false
        backend.show(result.chapter, result.anchor)
        flick.forceActiveFocus()
    }
    function openChapter(index) {
        chaptersWanted = false
        backend.show(index)
        flick.forceActiveFocus()
    }
    function scrollBy(distance) {
        scrolling.stop()
        flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + distance))
    }
    // A page turn glides, or the eye loses its line.
    function page(direction) {
        const from = scrolling.running ? scrolling.to : flick.contentY
        scrolling.stop()
        scrolling.from = flick.contentY
        scrolling.to = Math.max(0, Math.min(flick.contentHeight - flick.height, from + direction * flick.height * 0.85))
        scrolling.start()
    }

    Component.onCompleted: flick.forceActiveFocus()

    Shortcut { sequence: "Down"; enabled: !win.typing; onActivated: win.scrollBy(60) }
    Shortcut { sequence: "J"; enabled: !win.typing; onActivated: win.scrollBy(60) }
    Shortcut { sequence: "Up"; enabled: !win.typing; onActivated: win.scrollBy(-60) }
    Shortcut { sequence: "K"; enabled: !win.typing; onActivated: win.scrollBy(-60) }
    Shortcut { sequence: "Space"; enabled: !win.typing; onActivated: win.page(1) }
    Shortcut { sequence: "PgDown"; onActivated: win.page(1) }
    Shortcut { sequence: "Shift+Space"; enabled: !win.typing; onActivated: win.page(-1) }
    Shortcut { sequence: "PgUp"; onActivated: win.page(-1) }
    Shortcut { sequence: "Home"; enabled: !win.typing; onActivated: win.scrollBy(-flick.contentHeight) }
    Shortcut { sequence: "End"; enabled: !win.typing; onActivated: win.scrollBy(flick.contentHeight) }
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

    Connections {
        target: backend
        function onArrived(anchor, position) {
            scrolling.stop()
            column.forceLayout()
            let y = position
            for (let i = 0; anchor !== "" && i < blocks.count; i++) {
                if ((blocks.itemAt(i) as PageBlock)?.anchor === anchor) {
                    y = column.y + blocks.itemAt(i).y
                    break
                }
            }
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, y))
            Qt.callLater(chapters.reveal)
        }
    }

    // The page.
    Flickable {
        id: flick
        objectName: "page"
        anchors.fill: parent
        anchors.leftMargin: win.chaptersShown && !win.narrow ? side.width : 0
        clip: true
        // Dragging selects text; the wheel, a touchpad and touch still scroll.
        acceptedButtons: Qt.NoButton
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: column.y + column.implicitHeight + 48
        onContentYChanged: backend.position = contentY
        ScrollBar.vertical: ScrollBar {}

        NumberAnimation {
            id: scrolling
            target: flick
            property: "contentY"
            duration: 160
            easing.type: Easing.OutCubic
        }

        Column {
            id: column
            readonly property int margin: win.narrow ? 20 : 48
            width: Math.min(flick.width - 2 * margin, 62 * win.textSize)
            x: Math.max(margin, (flick.width - width) / 2)
            y: win.narrow ? 56 : 40

            Repeater {
                id: blocks
                model: backend.page
                delegate: PageBlock {
                    required property var modelData
                    required property int index
                    width: column.width
                    block: modelData
                    previous: index > 0 ? backend.page[index - 1].type : ""
                    window: win
                }
            }

            Item { width: 1; height: 40 }

            RowLayout {
                width: parent.width
                visible: backend.error === ""

                Repeater {
                    model: [backend.current - 1, backend.current + 1]
                    delegate: ItemDelegate {
                        id: turn
                        required property int modelData
                        required property int index
                        readonly property var target: backend.chapters[modelData]
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        opacity: target ? 1 : 0
                        enabled: !!target
                        focusPolicy: Qt.NoFocus
                        onClicked: win.openChapter(modelData)
                        background: Rectangle {
                            radius: theme.radius
                            color: turn.hovered ? win.faint : "transparent"
                            border.color: win.line
                        }
                        contentItem: Label {
                            text: !turn.target ? "" : turn.index === 0 ? "← " + turn.target.title : turn.target.title + " →"
                            horizontalAlignment: turn.index === 0 ? Text.AlignLeft : Text.AlignRight
                            elide: Text.ElideRight
                            color: win.quiet
                        }
                    }
                }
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

    ToolButton {
        id: menuButton
        visible: win.narrow
        x: 8
        y: 4
        text: "☰"
        focusPolicy: Qt.NoFocus
        onClicked: win.toggleChapters()
        Accessible.name: qsTr("Chapters")
    }

    MouseArea {
        anchors.fill: parent
        visible: win.narrow && win.chaptersShown
        onClicked: win.chaptersWanted = false
        Rectangle { anchors.fill: parent; color: "#80000000" }
    }

    // The chapters, or what the search found.
    Rectangle {
        id: side
        objectName: "side"
        visible: win.chaptersShown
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

            ListView {
                id: chapters
                objectName: "chapters"
                function reveal() {
                    const row = itemAtIndex(backend.current)
                    if (!row || row.y < contentY || row.y + row.height > contentY + height)
                        positionViewAtIndex(backend.current, ListView.Center)
                }
                visible: !win.searching
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                bottomMargin: 12
                boundsBehavior: Flickable.StopAtBounds
                model: backend.chapters
                ScrollBar.vertical: ScrollBar {}
                delegate: Column {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property bool first: index > 0 && backend.chapters[index - 1].section !== modelData.section
                    width: ListView.view.width

                    Label {
                        visible: entry.first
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
                        readonly property bool here: entry.index === backend.current
                        width: parent.width
                        height: Math.round(theme.textSize * 2.5)
                        leftPadding: 16
                        focusPolicy: Qt.NoFocus
                        onClicked: win.openChapter(entry.index)
                        background: Rectangle {
                            color: row.here ? Qt.alpha(theme.accent, 0.16) : row.hovered ? win.faint : "transparent"
                            Rectangle { visible: row.here; width: 3; height: parent.height; color: theme.accent }
                        }
                        contentItem: Label {
                            text: entry.modelData.title
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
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
                onModelChanged: currentIndex = count > 0 ? 0 : -1
                highlightMoveDuration: 0
                ScrollBar.vertical: ScrollBar {}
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
