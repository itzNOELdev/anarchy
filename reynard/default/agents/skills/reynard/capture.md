# Capture and Sharing

Read this before taking screenshots or screen recordings, extracting text from
the screen, or sharing files with other machines.

## Screenshots

```bash
reynard screenshot                            # Interactive smart-region flow
reynard capture screenshot region             # Select a region
reynard capture screenshot windows            # Pick a window
reynard capture screenshot fullscreen save    # Full screen, straight to disk (no editor)
reynard capture screenshot scroll             # Capture and stitch a scrolling region
reynard screenshot --editor=overlay           # Opt into annotation before output
```

The first argument picks the Snare mode (`smart|region|windows|fullscreen|scroll`). By default, a capture saves to disk, copies to the clipboard, and shows a notification with the shot's thumbnail and Open and Edit buttons. Use its Edit button to annotate, or pass `--editor=overlay` or `--editor=window` to edit before output. A second argument of `copy` or `save` sends the screenshot straight to that destination. Saved screenshots land in `~/Pictures/Screenshots` by default (override with `SNARE_SCREENSHOT_DIR`; the legacy `REYNARD_SCREENSHOT_DIR` is also honored by the Reynard command). Set `[output] autosave = false` in `~/.config/snare/snare.conf` to disable automatic saving; captures are then only copied and shown in a 7-second preview.

## Screen Recording

```bash
reynard screenrecord --fullscreen             # Start recording the full screen
# ...exercise whatever you want on film...
reynard screenrecord --stop-recording         # Stop; prints the saved path
reynard toggle visible-hotkeys on             # Show the hotkeys being pressed, never typing
```

Optional flags: `--with-desktop-audio`, `--with-microphone-audio`,
`--with-webcam` (plus `--webcam-device=` and `--webcam-size=`), and
`--resolution=<size>`. Without `--fullscreen` a region picker opens first.
Recordings land in the configured Videos directory (override with
`REYNARD_SCREENRECORD_DIR`). Resize a live webcam overlay with
`reynard capture webcam resize <smaller|larger|reset|small|medium|large>`.

If recording fails to start, rerun with `REYNARD_SCREENRECORD_DEBUG=true` to
collect a log at `$XDG_RUNTIME_DIR/reynard-screenrecord.log` (or `${XDG_STATE_HOME:-$HOME/.local/state}/reynard/reynard-screenrecord.log` without a session runtime directory) worth attaching to a bug
report.

## Text Capture (OCR)

```bash
reynard capture text    # Select a region; extracted text goes to the clipboard
reynard capture qr      # Select a QR code; its contents go to the clipboard
```

## Sharing Files

```bash
reynard share clipboard               # Share the clipboard via LocalSend
reynard share file <path...>          # Share files with nearby devices
reynard share folder <path>           # Share a folder

reynard tailscale send <machine> [file...]    # Taildrop to a tailnet machine (picker without files)
reynard tailscale receive [--once] [directory]  # Save incoming Taildrop files
```

Shrink large captures before sharing them:

```bash
reynard transcode [input] [format] [resolution]   # Re-encode pictures/videos for sharing (picker without input)
```

Turn audio or video into text or subtitles, on this computer, with the model dictation uses:

```bash
reynard transcribe meeting.m4a                # Print what is said
reynard transcribe talk.mp4 -o talk.srt       # Make subtitles (.srt or .vtt)
```
