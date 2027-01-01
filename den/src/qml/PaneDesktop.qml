import QtQuick
import QtQuick.Controls

SettingsPage {
    id: page
    configFiles: ["looknfeel"]
    resetPane: "desktop"
    pane: "desktop"
    title: qsTr("Windows")
    tagline: ({ dwindle: qsTr("Tiling"), scrolling: qsTr("Scrolling"), floating: qsTr("Floating"), orbit: qsTr("Orbit"), grid: qsTr("Grid"), atlas: qsTr("Atlas"), canvas: qsTr("Canvas"), deck: qsTr("Deck"), duo: qsTr("Duo"), zones: qsTr("Zones") })[backend.values["desktop.layout"]] || ""
    glyph: "\u{F05B2}"
    description: qsTr("Choose how windows are laid out, spaced, and focused.")

    lists: ["windowRules", "workspaces", "zoneSets", "overruled"]

    readonly property bool zonesInUse: inUse("zones")

    function inUse(layout) {
        return backend.values["desktop.layout"] === layout || (backend.lists.workspaces || []).some(w => w.layout === layout)
    }

    function pixels(v) { return qsTr("%1 px").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0)) }

    SettingsGroup {
        title: qsTr("Layout")
        OverruledRow {}
        footer: qsTr("Tiling fills the screen with windows side by side, floating lets you place them anywhere, and scrolling lines them up in a strip you scroll through. Orbit keeps one large window in the center with the others around it, and grid gives every window an equal share. Atlas and canvas have no edges: atlas keeps one window in the center with its neighbors around it, and canvas is an endless desk you place windows on. Deck keeps one window in front and the others behind it like cards, and duo keeps your main window beside the others, which share the other half as tabs. Zones divides the screen into areas that stay where they are, whatever is open.")
        ChoiceRow {
            setting: "desktop.layout"
            label: qsTr("Arrange new workspaces by")
            options: [
                { value: "dwindle", text: qsTr("Tiling"), glyph: "\u{F2047}", glyphFamily: "reynard" },
                { value: "floating", text: qsTr("Floating"), glyph: "\u{F2049}", glyphFamily: "reynard" },
                { value: "scrolling", text: qsTr("Scrolling"), glyph: "\u{F204B}", glyphFamily: "reynard" },
                { value: "orbit", text: qsTr("Orbit"), glyph: "\u{F204D}", glyphFamily: "reynard" },
                { value: "grid", text: qsTr("Grid"), glyph: "\u{F204F}", glyphFamily: "reynard" },
                { value: "atlas", text: qsTr("Atlas"), glyph: "\u{F2051}", glyphFamily: "reynard" },
                { value: "canvas", text: qsTr("Canvas"), glyph: "\u{F2053}", glyphFamily: "reynard" },
                { value: "deck", text: qsTr("Deck"), glyph: "\u{F2055}", glyphFamily: "reynard" },
                { value: "duo", text: qsTr("Duo"), glyph: "\u{F2057}", glyphFamily: "reynard" },
                { value: "zones", text: qsTr("Zones"), glyph: "\u{F2059}", glyphFamily: "reynard" }
            ]
        }
        ChoiceRow {
            visible: page.inUse("floating")
            setting: "desktop.snapOffer"
            keywords: qsTr("snap assist fill windows")
            label: qsTr("After a window snaps to a side")
            options: [
                { value: "on", text: qsTr("Offer the others for the rest") },
                { value: "off", text: qsTr("Do nothing") }
            ]
        }
        ChoiceRow {
            visible: page.inUse("deck")
            setting: "desktop.deckCards"
            keywords: qsTr("deck cards bars")
            label: qsTr("Cards that show behind the front one")
            options: [0, 1, 2, 3].map(count => ({ value: String(count), text: count.toLocaleString(Qt.locale(), 'f', 0) }))
        }
        ChoiceRow {
            visible: page.inUse("duo")
            setting: "desktop.duoMain"
            keywords: qsTr("duo main side")
            label: qsTr("Main window in Duo")
            sublabel: qsTr("On an upright screen, left is the top and right the bottom")
            options: [
                { value: "left", text: qsTr("Left") },
                { value: "right", text: qsTr("Right") }
            ]
        }
        ChoiceRow {
            visible: page.zonesInUse
            setting: "desktop.zones"
            keywords: qsTr("zones areas set custom")
            label: qsTr("Areas for zones")
            sublabel: qsTr("On the screen this window is on")
            options: (backend.lists.zoneSets || []).map(name => ({ value: name, text: name }))

            DenButton {
                text: qsTr("Make Your Own")
                onClicked: backend.act("zones.edit", [], [])
            }
        }
        ChoiceRow {
            visible: page.zonesInUse
            setting: "desktop.zonesFull"
            keywords: qsTr("zones full tabs")
            label: qsTr("When every area is taken, a new window")
            options: [
                { value: "share", text: qsTr("Shares one as a tab") },
                { value: "float", text: qsTr("Floats above them") }
            ]
        }
        ToggleRow {
            setting: "desktop.fullscreenDesktop"
            label: qsTr("Full screen desktop")
            sublabel: qsTr("Hides the bar and the gaps together, for the most room")
        }
        ToggleRow { setting: "desktop.dimInactive"; label: qsTr("Dim inactive windows") }
        ToggleRow {
            setting: "desktop.oneWindowRatio"
            keywords: qsTr("1-window ratio aspect")
            label: qsTr("Keep a lone window from stretching")
            sublabel: qsTr("A single window on a wide screen stays a comfortable shape instead of filling it")
        }
        ChoiceRow {
            visible: page.inUse("dwindle")
            setting: "desktop.tiling"
            keywords: qsTr("dwindle master stack main window")
            label: qsTr("Arrange tiled windows")
            sublabel: value === "master" ? qsTr("One large window, the rest stacked beside it") : qsTr("Each window splits the space of the last")
            options: [
                { value: "dwindle", text: qsTr("Dwindle") },
                { value: "master", text: qsTr("Master") }
            ]
        }
        ChoiceRow {
            visible: page.inUse("dwindle") && backend.values["desktop.tiling"] === "master"
            setting: "desktop.masterSide"
            keywords: qsTr("main window left right")
            label: qsTr("Large window in Master")
            options: [
                { value: "left", text: qsTr("On the left") },
                { value: "right", text: qsTr("On the right") }
            ]
        }
        ChoiceRow {
            visible: page.inUse("dwindle") && backend.values["desktop.tiling"] === "master"
            setting: "desktop.masterNew"
            label: qsTr("A new window in Master")
            options: [
                { value: "large", text: qsTr("Becomes the large one") },
                { value: "stack", text: qsTr("Joins the others") }
            ]
        }
        ToggleRow {
            visible: backend.values["desktop.layout"] === "dwindle" && backend.values["desktop.tiling"] !== "master"
            setting: "desktop.preserveSplit"
            label: qsTr("Keep how windows split when they move")
            sublabel: qsTr("Otherwise a window that moves may turn a side-by-side split into one above the other")
        }
        ChoiceRow {
            visible: backend.values["desktop.layout"] === "scrolling"
            setting: "desktop.scrolling"
            keywords: qsTr("vertical horizontal direction")
            label: qsTr("Scroll through windows")
            sublabel: qsTr("A workspace you turned by itself keeps its own way")
            options: [
                { value: "sideways", text: qsTr("Sideways") },
                { value: "down", text: qsTr("Up and down") }
            ]
        }
        SliderRow {
            visible: backend.values["desktop.layout"] === "scrolling"
            setting: "desktop.columnWidth"
            label: qsTr("Size of a new window")
            from: 0.2
            to: 1
            stepSize: 0.05
            format: v => qsTr("%1%").arg(Math.round(v * 100).toLocaleString(Qt.locale(), 'f', 0))
        }
    }

    SettingsGroup {
        title: qsTr("Gaps and Borders")
        ToggleRow { setting: "desktop.gaps"; label: qsTr("Show gaps") }
        SliderRow {
            setting: "desktop.gapsInner"
            keywords: qsTr("gap size")
            label: qsTr("Gap between windows")
            dimmed: backend.values["desktop.gaps"] === false || value === undefined
            to: 30
            format: page.pixels
        }
        SliderRow { setting: "desktop.gapsOuter"; label: qsTr("Gap at screen edges"); to: 60; format: page.pixels }
        SliderRow { setting: "desktop.borderSize"; label: qsTr("Window border"); to: 10; format: page.pixels }
        ToggleRow { setting: "desktop.resizeOnBorder"; label: qsTr("Resize windows by dragging their border") }
    }

    SettingsGroup {
        NavRow {
            label: qsTr("Workspaces")
            sublabel: qsTr("How many show, and the layout and wallpaper of each")
            glyph: "\u{F0A07}"
            onOpen: win.openSub("DesktopWorkspaces", qsTr("Workspaces"))
        }
        NavRow {
            label: qsTr("Window Rules")
            sublabel: qsTr("Open apps floating, on a workspace, at a size")
            glyph: "\u{F05B2}"
            detail: ((backend.lists.windowRules || {}).rules || []).length > 0
                    ? qsTr("%n rules", "", backend.lists.windowRules.rules.length) : ""
            onOpen: win.openSub("DesktopRules", qsTr("Window Rules"))
        }
    }

    SettingsGroup {
        title: qsTr("Focus and Pointer")
        ChoiceRow {
            setting: "desktop.followMouse"
            label: qsTr("Which window gets the keyboard")
            menuWidth: ui.s(300)
            options: [
                { value: 1, text: qsTr("The one under the pointer") },
                { value: 0, text: qsTr("The one you click") },
                { value: 2, text: qsTr("The one you click; scrolling follows the pointer") },
                { value: 3, text: qsTr("Only from the keyboard") }
            ]
        }
        ToggleRow {
            setting: "desktop.focusOnActivate"
            label: qsTr("Switch to apps that ask for attention")
            sublabel: qsTr("Such as a browser opening a link from another app")
        }
        ToggleRow {
            setting: "desktop.cursorWarps"
            label: qsTr("Move the pointer to focused windows")
            sublabel: qsTr("When you switch windows from the keyboard")
        }
        ToggleRow {
            setting: "desktop.warpOnWorkspace"
            label: qsTr("Move the pointer along when switching workspaces")
        }
        ToggleRow { setting: "desktop.hideOnKeyPress"; label: qsTr("Hide the pointer while typing") }
        ChoiceRow {
            setting: "desktop.hideCursor"
            label: qsTr("Hide the pointer when idle")
            options: [
                { value: 0, text: qsTr("Never") },
                { value: 3, text: qsTr("After %n seconds", "", 3) },
                { value: 5, text: qsTr("After %n seconds", "", 5) },
                { value: 10, text: qsTr("After %n seconds", "", 10) },
                { value: 30, text: qsTr("After %n seconds", "", 30) }
            ]
        }
    }
}
