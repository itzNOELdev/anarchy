# Screenshots & Recording

Everything you can grab off the screen hangs off the `Print Screen` key. One key on its own takes a picture, and the modifiers take a recording, a color, or the text inside a region. If your keyboard doesn't have a `Print Screen` key at all, `Super + Ctrl + Alt + C` takes the same screenshot, and `Super + Ctrl + C` opens the whole set as a menu.

| Hotkey | Function |
| ------ | -------- |
| `Print Screen` | Screenshot |
| `Super + Ctrl + Alt + C` | Screenshot |
| `Alt + Print Screen` | Screenrecord (or stop the one that's running) |
| `Super + Shift + Ctrl + Alt + C` | Screenrecord with no audio, skipping the menu (hit again to stop) |
| `Super + Print Screen` | Color picker |
| `Super + Ctrl + Print Screen` | Extract text from a region |
| `Super + Ctrl + C` | Capture menu |
| `Super + Ctrl + .` | Transcode a picture or video |

## Screenshots

Hit `Print Screen` (or `Super + Ctrl + Alt + C`) and Snare, Reynard's screenshot tool, captures the focused monitor before its overlay appears, so nothing shifts under you while you aim. Drag a freeform region, click a window to capture it, or click open space to capture the whole monitor. Press `S` before drawing to capture a scrolling region. Changed your mind? Hit the same key again to dismiss Snare.

After you select an area, Snare saves the capture, copies it to the clipboard, and shows a notification with its thumbnail, like a saved screen recording does. Choose Open to view the saved shot in your image viewer, or Edit to annotate it.

The annotation editor can draw arrows, lines, shapes, highlights, numbered markers, text, and secure redactions. It can also crop or cut out part of the image, extract its text, and add a backdrop. In the editor, press `Return` to copy and save the finished PNG, `Ctrl + C` to copy it without saving, or `Ctrl + S` to save it without copying.

Saved screenshots land in `~/Pictures/Screenshots` by default, with a name such as `screenshot-2026-08-13_14-22-05-firefox.png`. Set the `SNARE_SCREENSHOT_DIR` environment variable to use another directory. See [the FAQ](51-faq.md) for where to put environment variables. Snare creates the directory when it saves the first shot. Set `[output] autosave = false` in `~/.config/snare/snare.conf` to disable automatic saving; captures are then only copied, and shown in a preview for 7 seconds that you can keep on screen with its pin button or `Ctrl + P`.

From the terminal, `reynard screenshot` opens the same overlay, and you can choose its starting mode: `reynard capture screenshot region`, `windows`, `fullscreen`, or `scroll`. A second argument of `copy` or `save` sends the shot straight to that destination. To edit before output, use `reynard screenshot --editor=overlay` for a fullscreen editor or `reynard screenshot --editor=window` for a separate window.

### Driving the picker from the keyboard

While the selection is up, you don't have to use the mouse at all:

| Key | Function |
| --- | -------- |
| `S` | Toggle scrolling-region mode |
| `Super + Arrow keys` | Move among windows in Window mode |
| `Return` | Capture the highlighted window |
| `Ctrl + A` | Capture the full focused monitor |
| `R` | Restore the last region drawn in this session |
| `Esc` | Dismiss Snare |

These bindings only exist while Snare is open, so they can't collide with anything in your own config.

## Screen recording

`Alt + Print Screen` opens _Trigger > Capture > Screenrecord_, which asks what you want on the soundtrack: no audio, desktop audio, desktop plus microphone, or desktop plus microphone plus webcam. That last one only shows up if you actually have a camera plugged in. Pick one and Reynard's recording picker lets you drag a region or click a window or monitor. To skip the menu and record with no audio right away, hit `Super + Shift + Ctrl + Alt + C`.

The result is an MP4 in `~/Videos`, named `screenrecording-2026-08-13_14-22-05.mp4`. Set `REYNARD_SCREENRECORD_DIR` to change that, but note that unlike the screenshot directory, this one has to exist already, or the recording refuses to start.

Recording runs on gpu-screen-recorder, which encodes on the GPU at 60fps and falls back to the CPU if it has to. Anything larger than 4K is recorded at 4K, so the file plays everywhere.

While you're recording, a little indicator shows up in the top bar. Click it to stop. You can also stop with `Alt + Print Screen` again, or with the _Stop Screenrecording_ entry under _Trigger > Capture > Screenrecord_, which only appears while something is actually recording.

Stopping does a bit of tidying before it hands you the file: the first frame gets trimmed, and if there's audio, its loudness is evened out (to -14 LUFS) and the pop at the very start is muted out. Then a notification appears with a thumbnail from the recording so you can open or locate it right away.

### Showing the hotkeys you press

Making a video about how you do something? Turn on _Visible Hotkeys_ in the same menu (or run `reynard toggle visible-hotkeys`), and every hotkey you press shows up at the bottom of what you're recording, as the keys themselves. It works without a recording too, for a screen you share in a call. Turn it off in the same place when you're done.

Only combinations with `Super`, `Ctrl` or `Alt` are shown, never what you type, so a password won't end up in the video.

### The webcam overlay

When you record with a webcam, the camera appears as a pinned, cropped portrait window in the bottom-right corner of whatever you're recording. If it's sitting on top of something you need, resize it on the fly:

| Hotkey | Function |
| ------ | -------- |
| `Super + Alt + [` | Make the webcam overlay smaller |
| `Super + Alt + ]` | Make the webcam overlay larger |

There are three sizes (small, medium, and large) and the hotkeys step between them. Medium is the default. They're proportional to the recording, so the camera takes up the same share of the frame whether you're recording a 1080p monitor or a 6K one. And if you recorded a region rather than a whole display, the overlay anchors to that region's corner rather than the monitor's, so it stays inside the shot.

You can also call it directly with `reynard capture webcam resize small`, or `reset` to go back to medium.

## Sharing your screen in a call

When you hit the share button in a video call, whether that's in Google Meet, Zoom, Teams, or Slack in the browser or as a web app, Reynard opens its own picker and asks what the other side should see. It follows your theme, and shows a preview of every choice.

1. Start sharing from the call, the same way you would on any other system.
2. Pick what to share: one of your screens (that's the tab the picker opens on), a single window, or a region you drag out.
3. Click the preview. One click is enough.

Stop sharing from the call itself.

The same picker comes up for any other app that asks to capture your screen.

## Text, QR codes, and colors

`Super + Ctrl + Print Screen` selects a region and puts the text in it on the clipboard. That's covered in [text extraction](15-text-extraction-dictation.md#text-extraction).

_Trigger > Capture > QR Code_ does the same trick for QR codes. Select the region with the code in it, and the decoded value goes to the clipboard. It only looks for QR codes, not other barcodes.

The decoded value goes to the clipboard and nowhere else. It isn't printed, it isn't in the notification, and it doesn't stick around in [clipboard history](11-unified-clipboard-history.md#clipboard-history). QR codes routinely carry secrets, like the setup code for two-factor authentication, and you don't want that in a log. Pasting still works fine.

`Super + Print Screen` (or _Trigger > Capture > Color_) turns the cursor into an eyedropper. Click anything on screen and the color lands on the clipboard. Press the hotkey again to back out without picking.

## Transcoding before you share

A 4K screen recording or a raw HEIC off your phone is often too big to just send. `Super + Ctrl + .` (or _Trigger > Transcode_) fixes that. It offers you a fuzzy file picker over `~/Pictures` and `~/Videos`, then asks for a format and a size.

Pictures go to jpg or png at high, medium, or low, which cap the width at 3160, 2160, and 1080 pixels. Videos go to mp4 or an animated gif at 4k, 1080p, or 720p. The converted file is written next to the original with the resolution in the name (`demo-1080p.mp4`), and the path is copied to the clipboard as a file URI, so you can paste it directly into an app that takes file drops.

It works from the terminal too, if you already know what you want: `reynard transcode ~/Videos/demo.mov mp4 1080p`. There's also `reynard transcode ascii`, which turns an image into ASCII art. That one's mostly for [branding](42-branding.md).

## Text and subtitles from a recording

_Trigger > Transcribe_ writes down what's said in an audio or video file. Pick the file, then _Text_ or _Subtitles_, and the result is saved next to the original (`talk.txt` or `talk.srt`). A notification counts along and opens the result when it's done. Play the video in mpv, and it picks up the subtitles by itself.

From the terminal, `reynard transcribe meeting.m4a` prints the text, and `reynard transcribe talk.mp4 -o talk.srt` saves subtitles.

It happens on your computer, with the model [dictation](15-text-extraction-dictation.md) uses, and with the words you taught it. The one Reynard comes with knows only English. For other languages choose High or Max in _Settings > Dictation_, or use one just this once with `--model high`.

## Sending it somewhere

Once you've got the file, `Super + Ctrl + S` opens the Share menu and sends it to another device on your network via LocalSend. See [LocalSend](20-guis.md#localsend) for that.
