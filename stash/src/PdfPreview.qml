import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Pdf
import "Format.js" as Format

// Every page, scrolling, fitted to a comfortable reading width. Loaded on
// its own so a missing Qt PDF module only costs PDF previews.
Item {
    id: pdf

    // ↑ and ↓ move between the pages, or with only one, to the next item.
    readonly property bool scrolls: doc.pageCount > 1

    property var activeSelection: null
    property int activeSelectionPage: -1
    property bool searchOpen: false
    property bool thumbsOpen: false
    readonly property var tracked: new WeakSet()

    function toggleSearch() {
        searchOpen = !searchOpen
        if (searchOpen)
            pdfSearchInput.forceActiveFocus()
    }
    function fit() { view.scaleToWidth(Math.min(width - 48, 960), height) }
    function zoomBy(factor) { view.renderScale = Math.max(0.1, Math.min(10, view.renderScale * factor)) }
    function scroll(direction) { page(direction) }
    function page(direction) {
        view.goToPage(Math.max(0, Math.min(doc.pageCount - 1, view.currentPage + direction)))
    }
    function isVisibleInView(item) {
        if (!item || !item.visible)
            return false
        const bounds = item.mapToItem(view, 0, 0, item.width, item.height)
        return bounds.y + bounds.height > 0 && bounds.y < view.height
            && bounds.x + bounds.width > 0 && bounds.x < view.width
    }
    function trackSelections() {
        function walk(item) {
            if (!item)
                return
            if (item.contentItem && !pdf.tracked.has(item.contentItem)) {
                pdf.tracked.add(item.contentItem)
                item.contentItem.childrenChanged.connect(pdf.trackSelections)
            }
            if (typeof item.copyToClipboard === "function" && !pdf.tracked.has(item)) {
                pdf.tracked.add(item)
                item.textChanged.connect(() => {
                    if (item.text.length > 0) {
                        const previous = pdf.activeSelection
                        pdf.activeSelection = item
                        pdf.activeSelectionPage = item.page
                        if (previous && previous !== item)
                            previous.clear()
                    } else if (pdf.activeSelection === item) {
                        pdf.activeSelection = null
                        pdf.activeSelectionPage = -1
                    }
                })
            }
            const children = item.children || []
            for (let i = 0; i < children.length; ++i)
                walk(children[i])
        }
        walk(view)
    }
    function copy() {
        previewer.suppressCopyRelease(pdf.Window.window)
        const selection = pdf.activeSelection
        if (selection && selection.page === pdf.activeSelectionPage
                && selection.text.length > 0 && pdf.isVisibleInView(selection))
            selection.copyToClipboard()
    }

    PdfDocument {
        id: doc
        source: previewer.url
        onSourceChanged: {
            pdf.activeSelection = null
            pdf.activeSelectionPage = -1
            view.selectedText = ""
        }
        onStatusChanged: if (doc.status === PdfDocument.Ready) Qt.callLater(() => { pdf.fit(); pdf.trackSelections() })
    }

    Shortcut { sequence: "Ctrl+F"; context: Qt.WindowShortcut; onActivated: pdf.toggleSearch() }
    PdfSearchModel {
        id: searchModel
        document: doc
        searchString: pdfSearchInput.text
    }
    Rectangle {
        id: searchBar
        readonly property int animDuration: theme.reduceMotion || theme.openDuration <= 0
            ? 0 : Math.max(150, Math.min(220, theme.openDuration * 2))
        property real reveal: pdf.searchOpen ? 1 : 0
        Behavior on reveal { NumberAnimation { duration: searchBar.animDuration; easing.type: Easing.OutCubic } }
        visible: pdf.searchOpen || reveal > 0.01
        enabled: pdf.searchOpen
        z: 10
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 12
        width: Math.min(parent.width - 24, Math.round(340 * theme.textScale))
        height: Math.round(38 * theme.textScale)
        transform: Translate { y: Math.round(-(1 - searchBar.reveal) * (searchBar.height + 16)) }
        radius: Math.min(6, theme.radius)
        color: theme.background
        border.width: 1
        border.color: theme.accent
        RowLayout {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 4
            PlainField {
                id: pdfSearchInput
                Layout.fillWidth: true
                placeholderText: qsTr("Find in PDF…")
                onAccepted: searchModel.currentResult = (searchModel.currentResult + 1) % Math.max(1, searchModel.count)
                Keys.onEscapePressed: pdf.searchOpen = false
            }
            StashText {
                size: 11
                color: theme.secondaryForeground
                text: pdfSearchInput.text.length > 0 && searchModel.count > 0
                    ? qsTr("%1/%2").arg(searchModel.currentResult + 1).arg(searchModel.count) : ""
            }
            IconButton {
                glyph: "back"
                glyphSize: 12
                implicitWidth: 24; implicitHeight: 24
                enabled: searchModel.count > 0
                onClicked: searchModel.currentResult = (searchModel.currentResult - 1 + searchModel.count) % searchModel.count
            }
            IconButton {
                glyph: "forward"
                glyphSize: 12
                implicitWidth: 24; implicitHeight: 24
                enabled: searchModel.count > 0
                onClicked: searchModel.currentResult = (searchModel.currentResult + 1) % searchModel.count
            }
            IconButton {
                glyph: "close"
                glyphSize: 12
                implicitWidth: 24; implicitHeight: 24
                onClicked: { pdf.searchOpen = false; pdfSearchInput.text = "" }
            }
        }
    }
    // Collapsible PDF page thumbnail rail (Phase 12.3).
    Rectangle {
        id: thumbRail
        visible: pdf.thumbsOpen && doc.pageCount > 1
        z: 8
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: Math.round(112 * theme.textScale)
        color: theme.background
        border.width: 1
        border.color: Qt.alpha(theme.foreground, 0.12)
        ListView {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 8
            clip: true
            model: doc.pageCount
            delegate: Rectangle {
                required property int index
                width: ListView.view.width
                height: Math.round(116 * theme.textScale)
                color: view.currentPage === index ? Qt.alpha(theme.accent, 0.16) : "transparent"
                border.width: view.currentPage === index ? 1 : 0
                border.color: theme.accent
                PdfPageImage {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    height: parent.height - 20
                    document: doc
                    currentFrame: index
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(96, 96)
                }
                StashText {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    size: 10
                    color: theme.secondaryForeground
                    text: String(index + 1)
                }
                TapHandler { onTapped: view.goToPage(index) }
            }
        }
    }
    PdfMultiPageView {
        id: view
        anchors.left: thumbRail.visible ? thumbRail.right : parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        document: doc
        searchModel: searchModel
        visible: doc.status === PdfDocument.Ready
        Component.onCompleted: pdf.trackSelections()
    }

    StashText {
        anchors.centerIn: parent
        visible: doc.status === PdfDocument.Error
        text: qsTr("Couldn't open this PDF: %1").arg(doc.error)
        color: theme.foreground
    }

    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        spacing: 8
        visible: doc.pageCount > 1
        PlainButton {
            text: pdf.thumbsOpen ? qsTr("Hide Pages") : qsTr("Pages")
            onClicked: pdf.thumbsOpen = !pdf.thumbsOpen
        }
        Rectangle {
            width: pageLabel.implicitWidth + 20
            height: pageLabel.implicitHeight + 10
            radius: Math.min(4, theme.radius)
            color: theme.background
            StashText {
                id: pageLabel
                anchors.centerIn: parent
                text: {
                    return qsTr("Page %1 of %2").arg(Format.integer(view.currentPage + 1))
                                                .arg(Format.integer(doc.pageCount))
                }
                color: theme.secondaryForeground
                size: 12
            }
        }
    }
}
