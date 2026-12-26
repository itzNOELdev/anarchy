---
name: anarchy-make-plugin
description: >
  Make a new plugin for the Anarchy shell: a bar widget, a popup card, or a keyboard-driven panel, written in QML in ~/.config/anarchy/plugins/<username>.<name>/, following the theme and the shell's motion, checked with anarchy agent look plugin, and put on the bar. Also for writing QML in a cloned built-in plugin. Use when asked to make, build, or write a plugin, widget, bar indicator, or panel. Moving, adding, or removing existing widgets on the bar, and idle or lock settings, belong to the anarchy skill. Triggers: make a plugin, new widget, bar widget, show X in the bar, Quickshell, QML plugin, popup, panel.
---

# Making an Anarchy Shell Plugin

The bar, notification daemon, settings panel, and assorted overlays all run inside a single long-running Quickshell process (`anarchy-shell`). A plugin is a folder of QML under `~/.config/anarchy/plugins/<plugin-id>/` that runs inside it. Saving any file under the plugin folder reloads it, and `anarchy-shell shell reloadPlugins` forces a reload if a change somehow fails to apply. The built-in plugins in `$ANARCHY_PATH/shell/plugins/` are the reference for anything bigger than the examples here.

## A Bar Widget

A bar plugin is a folder `~/.config/anarchy/plugins/<username>.<name>/` (its id, e.g. `alice.counter`) with a manifest, the widget, and its strings:

```json
{
  "schemaVersion": 1,
  "id": "alice.counter",
  "name": "Counter",
  "version": "1.0.0",
  "author": "alice",
  "description": "Counts clicks in the bar",
  "kinds": ["bar-widget"],
  "entryPoints": { "barWidget": "BarWidget.qml" },
  "barWidget": { "displayName": "Counter", "description": "Counts clicks in the bar", "category": "Tools", "allowMultiple": false, "defaultSection": "right" }
}
```

`BarWidget.qml` extends `BarWidget` and draws itself with `WidgetButton`, which gives it the bar's font, colors, hover, tooltip, and press feedback. Its `text` is the label (an icon-font glyph or words), `active: true` draws it in the urgent color, and `onPressed` gets the mouse button:

```qml
import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "alice.counter"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property int count: 0

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: String(root.count)
    tooltipText: "Click to count, right-click to reset"
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) { root.count = 0 } else { root.count++ }
    }
  }
}
```

- Keep state in QML properties and drive time with a `Timer` that runs only while something is counting; an idle widget starts no timers or processes. Don't name a property after one every item already has (`state`, `visible`, `enabled`, `width`, `opacity`): `property int state` collides with the item's own `state`, and assigning to it fails.
- Run commands with `root.bar.run("anarchy-notification-send 'Counter' 'Reached 100'")`.
- Icons are Nerd Font glyphs written straight into the label text, as the built-in widgets do (`text: "󰐊"`). Find one by name in Nerd Fonts' table rather than by drawing the font, preferring the `md-` (Material Design) set the bar uses, then look at the widget to check it:

  ```bash
  curl -s https://raw.githubusercontent.com/ryanoasis/nerd-fonts/master/glyphnames.json \
    | jq -r 'to_entries[] | select(.key | test("^md-.*timer")) | "\(.key) \(.value.char)"'
  ```

  Copy the character it prints into the QML as it is. The `md-` glyphs lie past U+FFFF, so an escape needs braces, `"\u{F051F}"`: `"f"` is the glyph U+F051 followed by the letter f.
- A card that opens on click, for details that don't fit the bar, is a `PopupCard` in the widget, the way the media widget shows the playing track. It grows from the widget and fades, closes when the user clicks anywhere else (by calling the widget's `close()`). In the counter above, left click opens it and right click resets:

  ```qml
  property bool popupOpen: false
  function close() { popupOpen = false }

  WidgetButton {
    // ...as above, with:
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) { root.count = 0 } else { root.popupOpen = !root.popupOpen }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(280))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        text: "Counter"
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
      Text {
        textFormat: Text.PlainText
        text: root.count === 1 ? "1 click" : root.count + " clicks"
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }
    }
  }
  ```

  This needs `import qs.Commons as Commons` beside `import qs.Commons`. A keyboard-driven panel that a hotkey summons is more: `$ANARCHY_PATH/shell/plugins/panels/clock/` is the reference for that, for settings from `shell.json`, and for IPC.

Then check it, look at it, and put it on the bar. `anarchy agent look plugin <dir>` renders the widget on a strip of bar with the current theme, without touching the running bar, and lists the QML errors it logged; open the image it prints and fix what looks wrong. It shows the widget as it starts; `--set` gives its properties values first, to look at each state it can be in (running, alerting, empty) without editing the plugin. Saving any file under the plugin folder reloads it on the bar:

```bash
anarchy plugin validate ~/.config/anarchy/plugins/alice.counter
anarchy agent look plugin ~/.config/anarchy/plugins/alice.counter
anarchy agent look plugin ~/.config/anarchy/plugins/alice.counter --set count=1234
anarchy bar put alice.counter --section right
```

## Plugin UI Safety

Plugins run inside Anarchy's long-lived, unsandboxed shell. Treat text from network responses, files, IPC, settings, environment variables, and command output as untrusted.

- QML `Text` defaults to `Text.AutoText`. Do not bind untrusted data to an AutoText sink: markup-shaped input such as `<img src="https://example.invalid/tracker">` can be interpreted as rich text and load a resource.
- For display text owned by the plugin, set `textFormat: Text.PlainText`. Prefer a local `PlainText` component when the plugin has multiple text elements.

```qml
Text {
  textFormat: Text.PlainText
  text: modelData.name
}
```

- When passing dynamic text to an Anarchy-owned component whose internal `Text` format the plugin cannot set, neutralize markup in the plugin first with a helper of its own, and add a regression test; Anarchy ships no such helper. Never edit the packaged component to add a plain-text option: that belongs in a pull request to Anarchy.
- Bound and validate downloaded data before displaying or saving it: limit response and collection sizes, string lengths, identifiers, and timestamps.
- Keep network access explicit. Use fixed HTTPS sources, timeouts, response-size limits, and validation. For periodic background refreshes, disclose the behavior and let users enable or disable it. Never execute downloaded content or interpolate untrusted values into shell commands.
- Add regression coverage for markup-shaped input and every shared tooltip or notification sink that receives dynamic text.

## Plugin Motion

Motion in a plugin should feel like the rest of the shell. Most of it comes free from Anarchy's kit in `qs.Ui`: a `KeyboardPanel` grows out of its bar icon and fades, morphs into a neighbouring panel in the same bar section, and grows to fit content that arrives late; a `PopupCard` grows and fades; a `Button` gives a little when pressed. Build on those rather than animating your own open and close.

For anything the plugin animates itself, `import qs.Commons` and:

- Give every duration as `Style.duration(ms)`, never a bare number. It returns 0 when the user has turned animations off with `anarchy toggle animations`.
- Ease movement and entrances with `Style.easeOut` (`easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut`) or `Easing.OutCubic`. Never an ease-in curve, no bounce, and linear only for constant motion such as a spinner.
- Keep it under 300ms, with exits shorter than entrances. Something that opens and closes takes `Style.duration(Style.openDuration)` in and `Style.duration(Style.closeDuration)` out, as the shell's own panels do.
- Never scale from 0; start at `Style.closedScale` with opacity 0.
- Don't animate what a single keystroke opens or dismisses many times a day; it should just appear or go.
- Animate only for a reason: showing where something came from or went, confirming an input, or keeping a change from jumping.

```qml
import QtQuick
import qs.Commons

Item {
  property bool shown: false
  opacity: shown ? 1 : 0
  scale: shown ? 1 : Style.closedScale
  Behavior on opacity { NumberAnimation { duration: Style.duration(shown ? Style.openDuration : Style.closeDuration); easing.type: Easing.OutCubic } }
  Behavior on scale {
    NumberAnimation { duration: Style.duration(shown ? Style.openDuration : Style.closeDuration); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
  }
}
```

## Text

Write a plugin's text in English, straight in the QML, as the built-in plugins do. Set `textFormat: Text.PlainText` on any `Text` showing something from outside (a title, a file name), so markup in it is shown rather than run.

- Keep each sentence whole, with the values filled in by `.arg()` or concatenation, and say counts right: `count === 1 ? "1 file" : count + " files"`.
- Format dates and times with `Qt.locale(Commons.I18n.formatLocale)`, not `Qt.formatDate` or a bare `Qt.locale()`, so day and month names are in English like the rest of the shell.
- Keep brand names, units, and keyboard keys as they are.
- Don't borrow keys from `Commons.I18n`: it holds Anarchy's own strings, which can be renamed or dropped in any update.
