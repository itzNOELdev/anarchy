# Branding

The screensaver shows the REYNARD lettering and the About screen shows the logo. You can replace either with a picture of your own, such as a company logo, or with a few words. Both are changed in Settings.

### Screensaver

The screensaver's logo is in Settings, under _Lock Screen > Screensaver Art_.

![The screensaver animating the Reynard lettering](images/branding-screensaver.webp)

You have three choices there:

- **From a Picture** opens a file picker for a png or svg. The screensaver draws the shape of your picture in the effect's own colors, so a logo with a clear outline works far better than a photo.
- **Edit Text** opens `~/.config/reynard/branding/screensaver.txt` in your editor. Type or paste whatever you like: your name, ASCII art, a rude word.
- **Restore Reynard's** puts the REYNARD lettering back.

The screensaver comes up after each change so you can see it. The newer of the two wins: edit the text after choosing a picture, and the text is shown.

### About screen

The same three choices are under _General > About_, as _About Screen Art_, for the _About_ screen you get from the Reynard menu. The About window opens after each change.

While the window is open, a band of light sweeps across the art every few seconds. Your own art gets it too. Text with emoji or double-width characters in it stays still, and so does the screen if you keep a fastfetch config of your own.

Terminals that can't show pictures get the logo in Braille characters instead. Ghostty, Kitty and Foot all can.

![The About screen with the Reynard logo beside hardware and software details](images/branding-about.webp)

### Turning a picture into text

`reynard transcode ascii` turns a picture into text characters, if you like that look or want to edit the result:

```
reynard transcode ascii ~/logo.svg ~/.config/reynard/branding/screensaver.txt --width 100
```

It takes `--width` and `--height` in terminal columns and rows, a `--mode` of either `braille` (the default, and much finer) or `block`, a `--threshold` percentage for deciding which pixels count as part of the logo, and `--invert` for when your logo is light on a dark background. If a conversion comes out as a blob, the threshold is usually the knob to turn.

### Words instead of a logo

`reynard ascii` writes in large block letters, in a FIGlet font called Delta Corps Priest 1, so the screensaver can say something:

```
reynard ascii "Back in five" > ~/.config/reynard/branding/screensaver.txt
```

It takes the text as arguments, or reads it from a pipe when given none. The font has letters and spaces only, no digits or punctuation, so anything else is left out, and the command tells you which characters it dropped.
