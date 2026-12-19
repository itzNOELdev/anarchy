# Text Extraction & Dictation

Two ways to get text without typing it: pull it out of anything on screen, or speak it.

### Text Extraction

Hit `Super + Ctrl + Print Screen` to select a region on the screen for text extraction. Tesseract, an open source OCR (text recognition) engine, will then quickly convert that selection into text and place it on the clipboard. Then you just hit `Super + V` to paste. It's also under _Trigger > Capture_ in the Anarchy menu, with the rest of the [capture tools](14-screenshots-recording.md).

This is very helpful for grabbing addresses out of image footers or phone numbers embedded in website headlines.

![A notification confirming that text from the selection was copied to the clipboard](images/text-extraction.webp)

### Dictation

Hold down `Right Alt` and talk, and the dictated text appears in the focused input area when you let go. Or press `Alt + Space` to start dictating and again to stop.

Anarchy ships [Voxtype](https://voxtype.io/) as its dictation backend. It runs on your machine and loads a base English model that takes up 150MB. Select it through _Setup > Defaults > Dictation_ in the Anarchy menu, or with `anarchy default dictation voxtype`; it is already in the base image, so no install is needed. Change the model with `voxtype setup model`, and other settings in `~/.config/voxtype/config.toml`. Run `anarchy default dictation` to see the selected backend.

A few things to know about the keys:

- `Right Alt` also starts dictation when used together with another modifier, so use `Left Alt` for hotkeys that need Alt.
- On keyboard layouts where `Right Alt` is AltGr, including when such a layout is one you switch to, hold it on its own for a moment to dictate. AltGr pressed together with another key still types its character.
- If you set up dictation before `Alt + Space` became the default, you may still have `F9` for push-to-talk or `Super + Ctrl + X` to toggle dictation. The agents panel also uses `Super + Ctrl + X`. To free those keys for apps and the panel, remove any legacy dictation bindings under _Setup > Keyboard > Keybindings_.

For your own hotkeys and scripts, use `anarchy dictation start`, `anarchy dictation stop`, and `anarchy dictation toggle`. The selected backend handles the recording and transcription.

### Adding another backend

Additional backends can integrate without changing Anarchy:

- Provide an executable named `anarchy-dictation-<backend>` on `PATH` that accepts `start`, `stop`, and `toggle` and returns promptly, with a nonzero status on failure. `stop` must succeed when the provider is idle or unavailable.
- Provide `anarchy-install-dictation-<backend>` for setup; `anarchy default dictation <backend>` launches it. It configures the provider and calls `anarchy-dictation-use <backend>` after successful setup, which stops the previous backend and saves the selection.
- Backend names use lowercase letters, digits, and hyphens.
- Add a Defaults menu entry through an Anarchy menu extension to call that selector.
- Optional desktop integration can live in `${XDG_CONFIG_HOME:-$HOME/.config}/<backend>/shortcuts.lua`.
