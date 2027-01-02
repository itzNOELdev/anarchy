# Common Tweaks

These are the small changes people most often make to the look of Reynard. For where the config files live and how they work, see [configuration files](44-dotfiles.md).

Occasionally a system update has to restore a config to its original condition. If this happens, your changes aren't lost, but put in a `.bak.<timestamp>` file next to the original. Only the newest one is kept, so rename a backup you want to hold on to.

If you screw something up, you can restore an individual config via _Update > Troubleshooting_ in the Reynard menu (`Super + Space`). It asks first, keeps a backup, and the notification that follows has an _Undo_ button. If you _really_ screw everything up, see [resetting to the defaults](44-dotfiles.md#resetting-to-the-defaults).

### Reveal all tray icons all the time

By default, tray icons, like Dropbox, 1Password, or Steam, are hidden behind the tray expander arrow in the top bar, which reveals them when you hover it. If you'd like to have them exposed all the time, right-click the expander arrow to open the tray icon manager, then pin the icons you want to keep visible. You can also hide the ones you never want to see.

### Rounded window corners

Reynard's default design is one of square corners, but if you like to soften that up a bit, set _Window corners_ to _Rounded_ in Settings, under _Appearance_, or run `reynard hyprland corners rounded`. _As the theme sets them_ goes back to whatever the theme uses.

To pick your own radius, stay on _As the theme sets them_ (`reynard hyprland corners theme`), since Rounded and Sharp load after your config and override it. Then uncomment rounding in `~/.config/hypr/looknfeel.lua`:

```lua
hl.config({
  decoration = {
    -- Use round window corners.
    rounding = 8,
  },
})
```

### Remove window gaps

On laptop displays, some people prefer not to waste any pixels on window gaps (or even a top bar, which you can toggle off with `Super + Shift + Space`). Turn all gaps and borders off by switching off _Appearance > Windows > Gaps_ in the Reynard menu, or `Super + Shift + Backspace`. They stay off until you turn them back on.

### Making things easier to see

Reynard has a handful of settings for when the screen is hard to read or too busy:

- **Zoom the whole screen.** `Super + Ctrl + Z` zooms in on where the pointer is, and the view follows the pointer as you move. Press it again for more, and `Super + Ctrl + Alt + Z` to zoom all the way back out.
- **Bigger text everywhere.** The display panel in the top bar has a text size setting that scales text in Reynard's own menus and panels, in apps, and in terminals, without making everything else bigger. `reynard display text size 16` does it from a terminal, and `reynard display text size reset` goes back.
- **Bigger everything.** `Super + /` steps the display scaling up and `Super + Alt + /` steps it down. See [monitors](34-monitors.md).
- **Faster or slower motion.** In Settings, _Appearance > Motion_ sets how quickly app windows open and close, and the panels, menus, and dialogs of the shell and Reynard's own apps. From a terminal, use `reynard motion fast`, `relaxed`, or `instant`, or a time of your own in milliseconds, such as `reynard motion open 120` for panels or `reynard motion window-open 200` for app windows. `reynard motion default` puts it back.
- **No motion.** Switching off _Appearance > Animations_ in the Reynard menu turns off every animation. The blur behind see-through windows has a switch of its own in Settings, under _Appearance_.
- **Solid windows.** _Appearance > Windows > Opacity > Opaque_ stops anything showing through behind what you're reading. If you'd rather keep some of it, Settings has sliders for how see-through _Transparent_ and _Glassy_ are.
- **Dictation instead of typing.** Hold `Right Alt` and talk. See [dictation](15-text-extraction-dictation.md).

Reynard doesn't come with a screen reader, an on-screen keyboard, or sticky keys.
