import QtQuick
import QtQuick.Controls

// The buttons for how a folder is shown, and the ? for the shortcuts: quiet
// at the foot of the sidebar until the pointer is on one, and well clear of
// the buttons of a titlebar above the window. They act on the pane used last.
Row {
    id: buttons

    required property var pane
    readonly property var host: ApplicationWindow.window

    readonly property int buttonSize: Math.round(34 * theme.textScale)

    spacing: 4

    // Opens one of the menus over its button, with the keyboard in it. A
    // path being typed is put away first: left to lose its focus to the
    // menu, it would hand the keyboard back to the files from under the
    // open menu.
    function openMenu(menu, button) {
        if (pane.editingPath)
            pane.focusView()
        // A lazily loaded menu's ListView hasn't laid out its items yet on the
        // first open, leaving implicitHeight too small so the menu opens over
        // its button instead of above it.
        if (menu.contentItem && menu.contentItem.forceLayout)
            menu.contentItem.forceLayout()
        menu.popup(button, LayoutMirroring.enabled ? button.width - menu.width : 0, -menu.implicitHeight - 4)
    }

    AbstractButton {
        id: help
        // A file chooser is a dialog, not the place to learn Files' keys.
        visible: !chooser
        // As wide as the buttons beside it, the ? itself smaller.
        implicitWidth: buttons.buttonSize
        implicitHeight: buttons.buttonSize
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        text: qsTr("Keyboard shortcuts")
        Accessible.name: text
        onClicked: buttons.host.helpVisible = !buttons.host.helpVisible
        StashToolTip {
            visible: help.hovered
            text: help.text
        }
        contentItem: Item {
            Rectangle {
                anchors.centerIn: parent
                width: Math.round(19 * theme.textScale)
                height: Math.round(19 * theme.textScale)
                radius: width / 2
                color: "transparent"
                border.width: 1
                border.color: help.hovered ? theme.foreground : Qt.alpha(theme.secondaryForeground, 0.8)
                StashText {
                    anchors.centerIn: parent
                    text: "?"
                    size: 12
                    color: help.hovered ? theme.foreground : Qt.alpha(theme.secondaryForeground, 0.85)
                }
            }
        }
        background: null
    }
    // In a file chooser, the app's filters when it gives a choice of them:
    // a menu over the button, which names the one in use on hover.
    IconButton {
        id: filterButton
        quiet: true
        implicitWidth: buttons.buttonSize
        implicitHeight: buttons.buttonSize
        visible: !!chooser && chooser.filters.length > 1
        glyph: "filter"
        text: chooser ? chooser.filters[chooser.filter] || "" : ""
        active: filterMenu.visible
        // A second click closes it, as the sort button's does.
        onClicked: filterMenu.visible ? filterMenu.close() : buttons.openMenu(filterMenu, filterButton)
        StashMenu {
            id: filterMenu
            // A press on the button is left to its click, which closes it.
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
            Repeater {
                model: chooser ? chooser.filters : []
                StashMenuItem {
                    required property int index
                    required property string modelData
                    text: modelData
                    checked: index === chooser.filter
                    onTriggered: chooser.filter = index
                }
            }
        }
    }
    // Shows the current view; clicking moves to the next one.
    IconButton {
        quiet: true
        implicitWidth: buttons.buttonSize
        implicitHeight: buttons.buttonSize
        glyph: buttons.pane ? buttons.pane.viewMode : "columns"
        // Names what a click does, like the buttons beside it.
        text: !buttons.pane ? ""
            : buttons.pane.viewMode === "columns" ? qsTr("Show as list")
            : buttons.pane.viewMode === "list" ? qsTr("Show as grid")
            : qsTr("Show as columns")
        onClicked: if (buttons.pane) buttons.pane.cycleView()
    }
    IconButton {
        id: sortButton
        quiet: true
        implicitWidth: buttons.buttonSize
        implicitHeight: buttons.buttonSize
        // Shows the order in use, and says it on hover.
        glyph: buttons.pane ? buttons.pane.currentSort.glyph : "sort-name"
        text: buttons.pane ? (buttons.pane.sortTip || buttons.pane.currentSort.tip) : ""
        active: !!sortMenuLoader.item && sortMenuLoader.item.visible
        // A second click closes it.
        onClicked: {
            if (sortMenuLoader.item && sortMenuLoader.item.visible) {
                sortMenuLoader.item.close()
            } else {
                sortMenuLoader.active = true
                buttons.openMenu(sortMenuLoader.item, sortButton)
            }
        }
    }
    IconButton {
        id: iconButton
        quiet: true
        implicitWidth: buttons.buttonSize
        implicitHeight: buttons.buttonSize
        glyph: "palette"
        text: qsTr("Icon style")
        active: iconMenu.visible
        onClicked: {
            if (iconMenu.visible)
                iconMenu.close()
            else {
                iconMenu.packs = theme.installedIcons()
                buttons.openMenu(iconMenu, iconButton)
            }
        }
        StashMenu {
            id: iconMenu
            property var packs: []
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
            Repeater {
                model: [
                    { value: "desktop", label: qsTr("Follow desktop") },
                    { value: "papercraft", label: qsTr("Papercraft") },
                    { value: "symbolic", label: qsTr("Symbolic") }
                ].concat(iconMenu.packs.map(name => ({ value: "theme:" + name, label: name })))
                StashMenuItem {
                    required property var modelData
                    text: modelData.label
                    checked: theme.iconPreference === modelData.value
                    onTriggered: theme.iconPreference = modelData.value
                }
            }
        }
    }
    // Ctrl+F opens the filters from the keyboard, the name field
    // included: the funnel, like the buttons beside it, takes no Tab.
    Shortcut {
        sequence: "Ctrl+F"
        enabled: filterButton.visible && !filterMenu.visible && !(buttons.pane && buttons.pane.modalOpen)
        onActivated: buttons.openMenu(filterMenu, filterButton)
    }

    Loader {
        id: sortMenuLoader
        active: false
        visible: false
        source: "SortMenu.qml"
        onLoaded: {
            item.orders = Qt.binding(() => buttons.pane.sortOrders)
            item.target = Qt.binding(() => buttons.pane.paneBackend)
            // A press on the button it opens under is left to the button's
            // click, which closes it.
            item.closePolicy = Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent
        }
    }
}
