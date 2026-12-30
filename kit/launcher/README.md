# kit-launcher

An app launcher that costs next to nothing, for Anarchy's Tiny (`anarchy system tiny on`), where Hyprland runs without the shell. Super+Space lays one empty bar over the status bar: type, and the best match's name completes in faint text after what you typed, with the other matches beside it.

Enter starts the selected app, Tab completes it, the left and right arrow keys step through the matches, the up and down arrow keys step through the last 25 launches, Backspace and Ctrl+Backspace delete a character or a word, Ctrl+U clears, and Esc closes. Running it again while it's open closes it, so one key both opens and closes it, and it closes when it loses the keyboard.

The apps are the desktop entries the Anarchy launcher lists, minus `default/anarchy/launcher.hides`, in the session's language, matched on their name, generic name, keywords and id. They start as the Anarchy launcher starts them: `uwsm-app -- gtk-launch`, and `anarchy-launch-tui` for an app run in a terminal.

It also runs anarchy commands, completed as Tab completes them in the terminal: the top words (`theme`, `system`, ...) match beside the apps, and after one and a space the bar completes each next word from `anarchy-cmd-complete`, so `theme set tok` and Tab gives `theme set tokyo-night`, and Enter runs it as `anarchy theme set tokyo-night` through `anarchy-cmd-run` (opening a terminal only when the command produces output, asks for input, or fails), completing the last word first if it's partway.

It is a plain Wayland client with no toolkit: one layer-shell surface on the focused monitor, text drawn with FreeType into shared memory, keys read with xkbcommon, in the current theme's colors. It takes about 80 KB on disk and about 1 MB of memory of its own, and only while it's open.

```
kit-launcher
```

Build with `make` (needs `wayland`, `wayland-protocols`, `freetype2`, `pixman`, `libxkbcommon` and a C compiler) and install with `make install`.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
