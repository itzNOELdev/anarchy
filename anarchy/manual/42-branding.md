# Branding

The screensaver and the About screen both show the Anarchy logo, drawn in text characters. You can replace it with your company logo, your own art, or a few words. Both are changed under _Appearance > Branding_ in the Anarchy menu (`Super + Space`).

### Screensaver

Change the screensaver's logo under _Appearance > Branding > Screensaver_. It's an ASCII logo, so you can edit the text directly, but you can also hand it a png or svg image, and Anarchy converts that to ASCII. It looks pretty cool.

![The screensaver animating the Anarchy logo in text characters](images/branding-screensaver.webp)

There are three entries in that menu:

- **Edit Text** opens `~/.config/anarchy/branding/screensaver.txt` in your editor. Type or paste whatever you like: ASCII art, your name, a rude word. Save and quit, and the screensaver fires up immediately so you can see it.
- **Set From Image** opens a file picker for a png or svg, converts it to ASCII, and shows you the result. Logos with a clear silhouette work far better than photos.
- **Restore Default** puts the Anarchy logo back.

### About screen

The same three options are under _Appearance > Branding > About_ for the _About_ screen you get from the Anarchy menu, and they work identically. The default Anarchy mark comes from the image itself; `~/.config/anarchy/branding/about.txt` only exists once you choose your own art, and _Restore Default_ removes it so fastfetch reads the image logo again. The About window pops up after each change. The About art is converted to a smaller size than the screensaver's, since it has to fit in a window rather than fill your display.

While the window is open, a band of bright white light sweeps across the art every few seconds. Your own art gets it too, as long as every character in it is one column wide, which anything _Set From Image_ produces is. Art built from emoji or double-width characters stays still, and so does the screen if you keep a fastfetch config of your own. That's on purpose, not a bug.

![The About screen with the Anarchy logo beside hardware and software details](images/branding-about.webp)

### Converting images yourself

Both of the _Set From Image_ options are just calling `anarchy transcode ascii`, which you can run directly if you want control over the conversion:

```
anarchy transcode ascii ~/logo.svg ~/.config/anarchy/branding/screensaver.txt --width 100
```

It takes `--width` and `--height` in terminal columns and rows, a `--mode` of either `braille` (the default, and much finer) or `block`, a `--threshold` percentage for deciding which pixels count as part of the logo, and `--invert` for when your logo is light on a dark background. If a conversion comes out as a blob, the threshold is usually the knob to turn.

### Words instead of a logo

`anarchy ascii` draws text in Delta Corps Priest 1, the FIGlet font the Anarchy wordmark itself is drawn in, so a screensaver can say something rather than show a picture:

```
anarchy ascii "Back in five" > ~/.config/anarchy/branding/screensaver.txt
```

It takes the text as arguments, or reads it from a pipe when given none. The font has letters and spaces only, no digits or punctuation, so anything else is left out, and the command tells you which characters it dropped.
