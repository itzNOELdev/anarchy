# Text Extraction & Dictation

Two ways to get text without typing it: pull it out of anything on screen, or speak it.

### Text Extraction

Hit `Super + Ctrl + Print Screen` to select a region on the screen for text extraction. Tesseract, an open source OCR (text recognition) engine, will then quickly convert that selection into text and place it on the clipboard. Then you just hit `Super + V` to paste. It's also under _Trigger > Capture_ in the Reynard menu, with the rest of the [capture tools](14-screenshots-recording.md).

This is very helpful for grabbing addresses out of image footers or phone numbers embedded in website headlines.

![A notification confirming that text from the selection was copied to the clipboard](images/text-extraction.webp)

### Dictation

Hold down `Right Alt` and talk, and the dictated text appears in the focused input area when you let go. Or press `Alt + Space` to start dictating and again to stop.

While you talk, a small display at the bottom of the screen follows your voice and shows how long you have been going. A dictation stops by itself after five minutes, and the display counts down the last ten seconds. If nothing was heard or the text couldn't be typed, it says so.

Everything happens on your own computer, with [Voxtype](https://voxtype.io/), and nothing you say leaves it. It works from the first start, without a download or a graphics card.

How well it hears you depends on the model. Pick one in Settings, under _Dictation_, or with `reynard dictation model <name>`:

| Model | Good for | Languages | Download | Memory while you dictate |
| ----- | -------- | --------- | -------- | ------------------------ |
| Tiny | Short notes, on the least memory | English | 29 MB | 0.15 GB |
| Light | Fewer mistakes than Tiny | English | 66 MB | 0.25 GB |
| Medium | Any computer; the one you start with, and the best of the first three | English | Included | 0.3 GB |
| High | Even fewer mistakes, and other European languages | 25 European ones | 486 MB | 1 GB |
| Max | The fewest mistakes | 14, among them Arabic, Chinese, Japanese and Korean | 2.4 GB | 5 GB |

High and Max notice which language you speak. The memory is given back shortly after you stop talking. `reynard dictation model --remove high` deletes a downloaded model.

High and Max can also run on your graphics card, with _Run on_ on the same page or `reynard dictation device gpu`. That helps Max most, and takes video memory while you dictate. Without a graphics card to use, they stay on the processor, as the other three always do.

Music and videos pause while you talk and go on when you stop. To only turn them down, or to leave them alone, change _Music and videos_ on the same page or run `reynard dictation music lower` or `reynard dictation music keep`.

If it keeps misspelling a name, add the name under _Names and words_, or with `reynard dictation words add Reynard`. When that isn't enough, say what it types instead: `reynard dictation words add Hyprland "hyper land"` puts Hyprland wherever it would have typed "hyper land". `reynard dictation words` shows the list, and Jill hears these words too.

Voxtype can run many more models, for Hindi among others, and has settings of its own. _Advanced_ on the same Settings page opens them, or run `reynard voxtype config`.

Don't want dictation? Turn it off in Settings or under _Trigger > Toggle_ in the Reynard menu. That stops Voxtype and gives `Right Alt` and `Alt + Space` back to your apps.

A few things to know about the keys:

- `Right Alt` also starts dictation when used together with another modifier, so use `Left Alt` for hotkeys that need Alt.
- On keyboard layouts where `Right Alt` is AltGr, including when such a layout is one you switch to, hold it on its own for a moment to dictate. AltGr pressed together with another key still types its character.

For your own hotkeys and scripts, use `reynard dictation start`, `reynard dictation stop`, and `reynard dictation toggle`.

Tiny and Light are [Moonshine](https://github.com/moonshine-ai/moonshine) Tiny and Base by Useful Sensors, under the [MIT license](https://huggingface.co/handy-computer/moonshine-tiny-gguf/blob/main/LICENSE). Medium is [Parakeet TDT-CTC 110M](https://huggingface.co/nvidia/parakeet-tdt_ctc-110m) by NVIDIA and Suno, under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), in the smaller form [handy-computer](https://huggingface.co/handy-computer/parakeet-tdt_ctc-110m-gguf) made of it.
