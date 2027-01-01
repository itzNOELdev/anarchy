import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

SettingsPage {
    id: page
    configFiles: ["monitors", "hyprsunset"]
    resetPane: "displays"
    pane: "displays"
    title: qsTr("Displays")
    tagline: page.monitors.length > 0 ? qsTr("%n displays", "", page.enabled.length) : ""
    glyph: "\u{F0379}"
    lists: ["monitors", "hardware"]

    readonly property var monitors: backend.lists.monitors || []
    readonly property var enabled: monitors.filter(m => !m.disabled)
    // Numbered in the order Hyprland found them, so a number stays with its
    // display while it is moved around; the same here, in the arrangement,
    // and on the screens when identifying them.
    readonly property var numbered: enabled.slice().sort((a, b) => (a.id - b.id) || a.name.localeCompare(b.name))
    // Displays with a picture of their own, which have a place in the layout.
    readonly property var arranged: numbered.filter(m => !m.mirrorOf)
    property string selectedKey: ""
    // A display that is turned off has nothing to set but Turn On, so the
    // choice falls back to one that is on.
    readonly property var selected: enabled.find(m => m.key === selectedKey) || enabled.find(m => m.focused) || enabled[0] || monitors[0]
    readonly property string selectedMonBrightnessKey: selected && !selected.disabled ? "monitorBrightness:" + selected.name : ""
    readonly property var selectedBrightness: selectedMonBrightnessKey ? (backend.lists[selectedMonBrightnessKey] || ({})) : ({})
    onSelectedMonBrightnessKeyChanged: {
        if (selectedMonBrightnessKey && !backend.lists[selectedMonBrightnessKey])
            backend.load(selectedMonBrightnessKey)
    }
    readonly property bool applying: backend.busy.indexOf("monitors.apply") >= 0 || backend.busy.indexOf("monitors.restore") >= 0
    readonly property bool multiple: enabled.length > 1

    function label(m) { return m ? (m.model || m.name) : "" }
    function fullName(m) { return m ? (m.make ? m.make + " " + m.model : m.name) : "" }
    function numberOf(m) { return numbered.findIndex(o => o.key === m.key) + 1 }
    // The size a display takes up in the layout: its mode, turned when
    // rotated, divided by its scale.
    function logical(m) {
        const turned = m.transform % 2 === 1
        return { w: Math.round((turned ? m.height : m.width) / m.scale), h: Math.round((turned ? m.width : m.height) / m.scale) }
    }
    // The display a mirror shows.
    function mirrorTarget(m) { return enabled.find(o => o.key !== m.key && o.name === m.mirrorOf) }
    // Whether the user's own Hyprland files set this for the chosen display,
    // where a choice made here wouldn't stay.
    readonly property var decided: (selected && selected.fromFiles) || []
    function fromFiles(field) { return decided.indexOf(field) >= 0 || decided.indexOf("all") >= 0 }
    readonly property string decidedNames: {
        const names = { mode: qsTr("resolution"), position: qsTr("place"), scale: qsTr("scale"), transform: qsTr("rotation"),
                        mirror: qsTr("mirroring"), disabled: qsTr("on or off"), vrr: qsTr("adaptive sync"), bitdepth: qsTr("color depth"),
                        cm: qsTr("color mode") }
        const known = decided.filter(f => names[f]).map(f => names[f])
        if (known.length === 0) return qsTr("Hyprland reads it after what you choose here")
        const text = known.join(", ")
        return text.charAt(0).toUpperCase() + text.slice(1)
    }

    readonly property var resolutions: {
        if (!selected) return []
        const seen = []
        for (const m of selected.modes) {
            const r = m.split("@")[0]
            if (seen.indexOf(r) < 0) seen.push(r)
        }
        return seen.map(r => ({ value: r, text: r.replace("x", " × ") }))
    }
    readonly property string resolution: selected ? selected.width + "x" + selected.height : ""
    readonly property var rates: {
        if (!selected) return []
        const out = []
        for (const m of selected.modes) {
            const [r, hz] = m.split("@")
            if (r === resolution && out.findIndex(o => o.value === hz) < 0)
                out.push({ value: hz, text: qsTr("%1 Hz").arg(Number(hz).toLocaleString(Qt.locale(), 'f', 2)) })
        }
        return out
    }
    // Changing a display can leave it showing nothing, so like macOS the
    // change is undone unless it is confirmed in time. A null in `changes`
    // takes that choice back.
    property bool pending: false
    function apply(changes) {
        const map = {}
        map[selected.key] = changes
        pending = true
        backend.act("monitors.apply", [map], ["monitors"])
    }
    // Moving displays can't leave one dark, so it applies at once, with a
    // way back for a little while.
    property bool arrangementUndo: false
    function arrange(positions) {
        const map = {}
        for (const p of positions) {
            const m = monitors.find(o => o.key === p.key)
            if (m) map[m.key] = { position: p.x + "x" + p.y }
        }
        if (Object.keys(map).length === 0) return
        pending = false
        arrangementUndo = true
        undoTimer.restart()
        backend.act("monitors.apply", [map], ["monitors"])
    }
    Timer { id: undoTimer; interval: 12000; onTriggered: page.arrangementUndo = false }

    function setWorkspace(id, here) {
        const change = {}
        change[String(id)] = here ? selected.name : ""
        backend.act("monitors.workspaces", [change], ["monitors"])
    }

    Connections {
        target: backend
        function onActionFinished(action, error) {
            if (action !== "monitors.apply" || !page.pending) return
            if (error.length === 0) confirm.open()
            else page.pending = false
        }
    }

    IdentifyOverlay {
        id: identify
        visible: false
        monitors: page.numbered.map(m => ({ name: m.name, number: page.numberOf(m), label: page.label(m) }))
    }

    // ---- Arrangement --------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: page.multiple ? ui.s(260) : ui.s(200)
        radius: theme.radius
        color: ui.normalFill
        border.color: ui.normalBorder

        DisplayArrangement {
            id: arrangement
            anchors.fill: parent
            anchors.margins: ui.s(12)
            anchors.bottomMargin: page.multiple ? ui.s(40) : ui.s(12)
            selectedKey: page.selected ? page.selected.key : ""
            monitors: page.arranged.map(m => {
                const size = page.logical(m)
                const mirrors = page.enabled.filter(o => o.mirrorOf && page.mirrorTarget(o) && page.mirrorTarget(o).key === m.key)
                return {
                    key: m.key, x: m.x, y: m.y, w: size.w, h: size.h,
                    label: page.label(m), number: page.numberOf(m), primary: m.primary === true,
                    detail: qsTr("%1 × %2").arg(m.width).arg(m.height) + " · "
                            + qsTr("%1 Hz").arg(Math.round(m.refreshRate).toLocaleString(Qt.locale(), 'f', 0)),
                    mirrors: mirrors.map(o => page.label(o)).join(", ")
                }
            })
            onPicked: key => page.selectedKey = key
            onArranged: positions => page.arrange(positions)
        }

        RowLayout {
            visible: page.multiple
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: ui.s(8) }
            spacing: ui.s(8)
            Text {
                Layout.fillWidth: true
                text: page.arrangementUndo ? qsTr("Displays moved.")
                      : page.arranged.length > 1 ? qsTr("Drag a display to place it beside another.") : ""
                color: ui.muted
                font.family: ui.font
                font.pixelSize: ui.caption
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                textFormat: Text.PlainText
            }
            DenButton {
                visible: page.arrangementUndo
                text: qsTr("Undo")
                onClicked: {
                    page.arrangementUndo = false
                    undoTimer.stop()
                    backend.act("monitors.restore", [], ["monitors"])
                }
            }
            DenButton {
                text: qsTr("Identify")
                glyph: "\u{F0379}"
                tooltip: qsTr("Show each display's number on the display itself")
                onClicked: identify.show()
            }
        }
        DenButton {
            visible: !page.multiple && page.enabled.length > 0
            anchors { right: parent.right; bottom: parent.bottom; margins: ui.s(8) }
            flat: true
            glyph: "\u{F0379}"
            tooltip: qsTr("Show each display's number on the display itself")
            onClicked: identify.show()
        }
    }

    SettingsGroup {
        visible: !!page.selected && !page.selected.disabled
        title: page.selected ? (page.multiple ? qsTr("%1 · Display %2").arg(page.fullName(page.selected)).arg(page.numberOf(page.selected).toLocaleString(Qt.locale(), 'f', 0))
                                              : page.fullName(page.selected)) : ""
        footer: page.applying ? qsTr("Applying…")
              : qsTr("Changes are undone after 15 seconds unless you keep them, in case the display goes dark.")

        ButtonRow {
            visible: page.decided.length > 0
            label: qsTr("Set in your own Hyprland files")
            sublabel: page.decidedNames
            text: qsTr("Open")
            onClicked: backend.act("edit", ["monitors"])
        }
        SettingRow {
            visible: page.multiple && !page.selected.mirrorOf
            label: qsTr("Main display")
            sublabel: qsTr("The pointer starts here, and workspaces are counted from here")
            DenToggle {
                checked: !!page.selected && page.selected.primary === true
                onToggled: backend.act("monitors.primary", [checked ? "" : page.selected.key], ["monitors"])
                Accessible.name: qsTr("Main display")
            }
        }
        SettingRow {
            visible: page.multiple
            label: qsTr("Mirror")
            sublabel: qsTr("Show the same picture as another display")
            ChoiceBox {
                id: mirrorBox
                maxWidth: ui.s(220)
                readonly property var target: page.selected ? page.mirrorTarget(page.selected) : undefined
                model: [{ value: "", text: qsTr("Don't mirror") }].concat(
                           page.enabled.filter(o => page.selected && o.key !== page.selected.key && !o.mirrorOf)
                               .map(o => ({ value: o.key, text: page.label(o) })))
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("mirror")
                currentIndex: Math.max(0, model.findIndex(o => o.value === (page.selected && page.selected.mirrorOf && target ? target.key : "")))
                onActivated: {
                    if (currentValue.length > 0) {
                        page.apply({ mirror: currentValue })
                        return
                    }
                    // Back to a picture of its own: beside the others.
                    let right = 0
                    for (const m of page.arranged)
                        if (m.key !== page.selected.key) right = Math.max(right, m.x + page.logical(m).w)
                    page.apply({ mirror: null, position: right + "x0" })
                }
                Accessible.name: qsTr("Mirror")
            }
        }
        SettingRow {
            label: qsTr("Resolution")
            busy: page.applying
            ChoiceBox {
                maxWidth: ui.s(220)
                model: page.resolutions
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("mode")
                currentIndex: page.resolutions.findIndex(r => r.value === page.resolution)
                onActivated: {
                    // Keep the refresh rate if the new resolution has it.
                    const modes = page.selected.modes.filter(m => m.split("@")[0] === currentValue)
                    const same = modes.find(m => Math.abs(Number(m.split("@")[1]) - page.selected.refreshRate) < 0.5)
                    page.apply({ mode: same || modes[0] })
                }
                Accessible.name: qsTr("Resolution")
            }
        }
        SettingRow {
            label: qsTr("Refresh rate")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: page.rates
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("mode")
                currentIndex: page.selected ? page.rates.findIndex(r => Math.abs(Number(r.value) - page.selected.refreshRate) < 0.01) : -1
                onActivated: page.apply({ mode: page.resolution + "@" + currentValue })
                Accessible.name: qsTr("Refresh rate")
            }
        }
        SettingRow {
            label: qsTr("Rotation")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: [
                    { value: 0, text: qsTr("Standard") }, { value: 1, text: qsTr("90°") },
                    { value: 2, text: qsTr("180°") }, { value: 3, text: qsTr("270°") }
                ]
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("transform")
                currentIndex: page.selected ? Math.max(0, Math.min(3, page.selected.transform)) : -1
                onActivated: page.apply({ transform: currentValue })
                Accessible.name: qsTr("Rotation")
            }
        }
        SettingRow {
            visible: page.selectedBrightness.supported === true
            label: qsTr("Display brightness")
            sublabel: qsTr("Internal backlight, DDC/CI, or Apple display")
            RowLayout {
                spacing: ui.s(8)
                DenSlider {
                    id: monBright
                    Layout.preferredWidth: ui.s(190)
                    from: 1; to: 100; stepSize: 1
                    value: page.selectedBrightness.value !== undefined ? page.selectedBrightness.value : 50
                    onPressedChanged: {
                        if (!pressed && page.selected)
                            backend.act("display.monitorBrightness", [page.selected.name, Math.round(value)], [page.selectedMonBrightnessKey])
                    }
                    Accessible.name: qsTr("Display brightness")
                }
                Text {
                    text: qsTr("%1%").arg(Math.round(monBright.value).toLocaleString(Qt.locale(), 'f', 0))
                    color: ui.fg
                    font.family: ui.font
                    font.pixelSize: ui.small
                    Layout.preferredWidth: ui.s(44)
                    horizontalAlignment: Text.AlignRight
                    textFormat: Text.PlainText
                }
            }
        }
        ButtonRow {
            visible: page.multiple
            label: qsTr("Turn off this display")
            text: qsTr("Turn Off")
            onClicked: page.apply({ disabled: true })
        }
        ButtonRow {
            visible: !!page.selected && page.selected.managed === true
            label: qsTr("Start afresh with this display")
            sublabel: qsTr("Forgets what you chose for it, here or in the bar")
            text: qsTr("Reset")
            onClicked: backend.act("monitor.reset", [page.selected.key], ["monitors"])
        }
    }

    SettingsGroup {
        visible: !!page.selected && !page.selected.disabled && !page.selected.mirrorOf && !!page.selected.scales
        title: qsTr("Scale")
        footer: qsTr("Larger makes text and windows bigger.")
        keywords: qsTr("zoom size bigger smaller dpi custom")
        ScalePicker { display: page.selected }
    }

    SettingsGroup {
        visible: page.multiple && !!page.selected && !page.selected.disabled && !page.selected.mirrorOf
        title: qsTr("Workspaces")
        readonly property string style: backend.values["display.workspaces"] || "own"
        footer: style === "counted" ? qsTr("The numbers go on from one display to the next: 1 to 10 on the first, 11 to 20 on the second. Your hotkeys still mean the workspaces of the display you're using.")
              : style === "shared" ? qsTr("Each number exists once and opens on whichever display you're using. The ones you choose here always open on %1.").arg(page.label(page.selected))
              : qsTr("Every display has workspaces 1 to 10 of its own, and your hotkeys mean those of the display you're using.")
        ChoiceRow {
            setting: "display.workspaces"
            label: qsTr("Numbers on your displays")
            keywords: qsTr("workspace numbers monitors shared independent separate")
            options: [
                { value: "own", text: qsTr("1 to 10 on each") },
                { value: "counted", text: qsTr("Counted across displays") },
                { value: "shared", text: qsTr("One set for all") }
            ]
        }
        SettingRow {
            id: workspacesRow
            visible: backend.values["display.workspaces"] === "shared"
            label: qsTr("Open on this display")
            // One line of ten when there is room beside the label, two of
            // five when there isn't.
            Flow {
                width: Math.min(ui.s(28) * 10 + ui.s(4) * 9, Math.max(ui.s(28) * 5 + ui.s(4) * 4, workspacesRow.controlRoom - ui.s(220)))
                spacing: ui.s(4)
                Repeater {
                    model: 10
                    delegate: DenButton {
                        required property int index
                        readonly property int workspace: index + 1
                        readonly property var owner: page.monitors.find(m => (m.workspaces || []).indexOf(workspace) >= 0)
                        readonly property bool here: !!owner && !!page.selected && owner.key === page.selected.key
                        width: ui.s(28)
                        text: workspace.toLocaleString(Qt.locale(), 'f', 0)
                        selected: here
                        highlighted: here
                        tooltip: here ? qsTr("Workspace %1 opens here").arg(text)
                               : owner ? qsTr("Workspace %1 opens on %2").arg(text).arg(page.label(owner))
                               : qsTr("Workspace %1 opens wherever you are").arg(text)
                        enabled: backend.busy.indexOf("monitors.workspaces") < 0
                        onClicked: page.setWorkspace(workspace, !here)
                    }
                }
            }
        }
    }

    SettingsGroup {
        id: advanced
        visible: !!page.selected && !page.selected.disabled
        property bool open: false
        title: qsTr("Advanced")
        summary: qsTr("Adaptive sync, color depth, HDR")
        collapsible: true
        collapsed: !open
        onToggle: open = !open
        footer: advanced.open ? qsTr("Not every display supports these; if the picture goes wrong, it comes back in 15 seconds.") : ""
        readonly property var saved: page.selected ? (page.selected.saved || {}) : ({})
        readonly property string cm: saved.cm || (page.selected ? page.selected.cm : "")
        readonly property bool hdr: cm.startsWith("hdr")

        SettingRow {
            visible: advanced.open
            label: qsTr("Adaptive sync")
            sublabel: qsTr("Matches the refresh rate to games and video to stop tearing")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: [
                    { value: 0, text: qsTr("Off") }, { value: 1, text: qsTr("On") },
                    { value: 2, text: qsTr("Full screen only") }, { value: 3, text: qsTr("Full-screen games and video") }
                ]
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("vrr")
                currentIndex: page.selected ? Math.max(0, Math.min(3, page.selected.vrr)) : -1
                onActivated: page.apply({ vrr: currentValue })
                Accessible.name: qsTr("Adaptive sync")
            }
        }
        SettingRow {
            visible: advanced.open
            label: qsTr("10-bit color")
            sublabel: qsTr("Smoother gradients, on displays and cables that carry it")
            DenToggle {
                checked: advanced.saved.bitdepth === 10 || (!!page.selected && page.selected.tenBit === true)
                interactive: !page.applying && !page.fromFiles("bitdepth")
                onToggled: page.apply({ bitdepth: checked ? null : 10 })
                Accessible.name: qsTr("10-bit color")
            }
        }
        SettingRow {
            visible: advanced.open
            label: qsTr("Color mode")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: [
                    { value: "auto", text: qsTr("Automatic") }, { value: "srgb", text: qsTr("Standard (sRGB)") },
                    { value: "wide", text: qsTr("Wide color") }, { value: "hdr", text: qsTr("HDR") }
                ]
                textRole: "text"; valueRole: "value"
                enabled: !page.applying && !page.fromFiles("cm")
                currentIndex: model.findIndex(o => o.value === (advanced.hdr ? "hdr" : advanced.cm))
                onActivated: page.apply(currentValue !== "hdr" && advanced.hdr ? { cm: currentValue, bitdepth: null } : { cm: currentValue })
                Accessible.name: qsTr("Color mode")
            }
        }
        ChoiceRow {
            visible: advanced.open && !advanced.hdr
            setting: "display.autoHdr"
            label: qsTr("HDR for full-screen games and video")
            sublabel: qsTr("On every display that can, while the rest stays as it is")
            options: [
                { value: "off", text: qsTr("Off") }, { value: "on", text: qsTr("On") },
                { value: "edid", text: qsTr("On, with the display's own colors") }
            ]
        }
        Repeater {
            model: [
                { key: "sdr_max_luminance", live: "white", label: qsTr("White of regular content"), from: 80, to: 400, step: 10, nits: true },
                { key: "sdrbrightness", live: "sdrBrightness", label: qsTr("Brightness of regular content"), from: 0.5, to: 2, step: 0.05 },
                { key: "sdrsaturation", live: "sdrSaturation", label: qsTr("Saturation of regular content"), from: 0.5, to: 1.5, step: 0.05 }
            ]
            delegate: SettingRow {
                required property var modelData
                visible: advanced.open && advanced.hdr
                label: modelData.label
                RowLayout {
                    spacing: ui.s(8)
                    DenSlider {
                        id: sdr
                        Layout.preferredWidth: ui.s(190)
                        from: modelData.from; to: modelData.to; stepSize: modelData.step
                        snapMode: DenSlider.SnapAlways
                        enabled: !page.applying
                        value: advanced.saved[modelData.key] !== undefined ? advanced.saved[modelData.key]
                             : page.selected ? page.selected[modelData.live] : 1
                        onPressedChanged: {
                            if (pressed) return
                            const change = {}
                            change[modelData.key] = Math.round(value * 100) / 100
                            page.apply(change)
                        }
                        Accessible.name: modelData.label
                    }
                    Text {
                        text: modelData.nits ? qsTr("%1 nits").arg(Math.round(sdr.value).toLocaleString(Qt.locale(), 'f', 0))
                            : qsTr("%1%").arg(Math.round(sdr.value * 100).toLocaleString(Qt.locale(), 'f', 0))
                        color: ui.fg
                        font.family: ui.font
                        font.pixelSize: ui.small
                        Layout.preferredWidth: ui.s(64)
                        horizontalAlignment: Text.AlignRight
                        textFormat: Text.PlainText
                    }
                }
            }
        }
        SettingRow {
            visible: advanced.open && advanced.hdr
            label: qsTr("Darkest black of regular content")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: [{ value: 0.005, text: qsTr("Deep") }, { value: 0.05, text: qsTr("Balanced") }, { value: 0.2, text: qsTr("Raised") }]
                textRole: "text"; valueRole: "value"
                enabled: !page.applying
                currentIndex: !page.selected ? -1 : page.selected.black <= 0.015 ? 0 : page.selected.black <= 0.1 ? 1 : 2
                onActivated: page.apply({ sdr_min_luminance: currentValue })
                Accessible.name: qsTr("Darkest black of regular content")
            }
        }
        SettingRow {
            visible: advanced.open && advanced.hdr
            label: qsTr("Tone curve of regular content")
            ChoiceBox {
                maxWidth: ui.s(220)
                model: [{ value: "gamma22", text: qsTr("Gamma 2.2") }, { value: "srgb", text: qsTr("sRGB") }]
                textRole: "text"; valueRole: "value"
                enabled: !page.applying
                currentIndex: page.selected && page.selected.curve === "srgb" ? 1 : 0
                onActivated: page.apply({ sdr_eotf: currentValue })
                Accessible.name: qsTr("Tone curve of regular content")
            }
        }
    }

    SettingsGroup {
        visible: page.monitors.some(m => m.disabled)
        title: qsTr("Turned Off")
        Repeater {
            model: page.monitors.filter(m => m.disabled)
            delegate: ButtonRow {
                required property var modelData
                label: modelData.description || modelData.name
                text: qsTr("Turn On")
                onClicked: backend.act("monitors.apply", [{ [modelData.key]: { disabled: false } }], ["monitors"])
            }
        }
    }

    SettingsGroup {
        visible: win.caps.backlight === true
        SliderRow {
            setting: "display.brightness"
            label: qsTr("Brightness")
            from: 1; to: 100
            live: true
            format: v => qsTr("%1%").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
    }
    SettingsGroup {
        footer: backend.values["display.nightSchedule"] === true
                ? qsTr("Colors warm up at the start time and go back to normal at the end time, every day.")
                : qsTr("A schedule warms the colors every evening without thinking about it.")
        ToggleRow {
            setting: "display.nightLight"
            label: qsTr("Night Light")
            sublabel: qsTr("Warmer colors that are easier on the eyes at night")
        }
        ToggleRow { setting: "display.nightSchedule"; label: qsTr("Turn on by schedule") }
        ChoiceRow {
            visible: backend.values["display.nightSchedule"] === true
            setting: "display.nightStart"
            label: qsTr("From")
            options: (backend.meta("display.nightStart").choices || []).map(t => ({ value: t, text: t }))
        }
        ChoiceRow {
            visible: backend.values["display.nightSchedule"] === true
            setting: "display.nightEnd"
            label: qsTr("To")
            options: (backend.meta("display.nightEnd").choices || []).map(t => ({ value: t, text: t }))
        }
        SliderRow {
            setting: "display.nightTemperature"
            label: qsTr("Warmth")
            from: 5500; to: 2500; stepSize: 100
            fromText: qsTr("Less warm"); toText: qsTr("More warm")
            format: v => qsTr("%1 K").arg(Math.round(v).toLocaleString(Qt.locale(), 'f', 0))
        }
    }

    SettingsGroup {
        visible: (backend.lists.hardware || {}).laptop === true
        title: qsTr("Laptop Screen")
        footer: qsTr("With another display connected, the laptop's own screen can turn off or show the same picture.")
        ToggleRow { setting: "display.laptopScreen"; label: qsTr("Use the laptop's screen") }
        ToggleRow { setting: "display.mirror"; label: qsTr("Mirror the laptop's screen") }
    }

    SettingsGroup {
        visible: (backend.lists.hardware || {}).hybridGpu === true
        title: qsTr("Graphics")
        footer: qsTr("Hybrid lets apps use the dedicated graphics card. Integrated turns it off to save power, and Smart turns it off except for apps that ask for it. Switching takes effect at once.")
        ChoiceRow {
            setting: "display.gpuMode"
            label: qsTr("Graphics mode")
            glyph: "\u{F08AE}"
            options: [
                { value: "integrated", text: qsTr("Integrated") },
                { value: "hybrid", text: qsTr("Hybrid") },
                { value: "smart", text: qsTr("Smart") }
            ]
        }
    }

    DenDialog {
        id: confirm
        title: qsTr("Keep these display settings?")
        acceptText: qsTr("Keep Changes")
        rejectText: qsTr("Revert")
        closePolicy: Popup.NoAutoClose
        property int remaining: 15
        onAboutToShow: { remaining = 15; countdown.start() }
        onAboutToHide: countdown.stop()
        onAccepted: page.pending = false
        onRejected: confirm.revert()
        Timer {
            id: countdown
            interval: 1000
            repeat: true
            onTriggered: {
                confirm.remaining--
                if (confirm.remaining <= 0) { confirm.close(); confirm.revert() }
            }
        }
        function revert() {
            if (page.pending)
                backend.act("monitors.restore", [], ["monitors"])
            page.pending = false
        }
        Text {
            Layout.fillWidth: true
            text: qsTr("Going back to the previous settings in %n seconds.", "", confirm.remaining)
            horizontalAlignment: Text.AlignLeft
            color: ui.muted
            font.family: ui.font
            font.pixelSize: ui.small
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
    }
}
