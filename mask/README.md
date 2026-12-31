# Face Unlock

What opens the Anarchy desktop when it sees its owner. The folder is called `mask`, after the mask on a ferret's face; to the user it is only ever "Face Unlock", and `anarchy security face` is how to use it. It is off until it is set up, and the password always works.

How it is meant to work is in [its spec](../docs/superpowers/specs/2026-12-31-face-unlock-design.md). It follows [`palprateek/omafaze`](https://github.com/palprateek/omafaze) (MIT), itself a port of [`L0adn9/omaFace`](https://github.com/L0adn9/omaFace) (MIT): what is looked at, in which order, and the limits are theirs. The code is written anew and far shorter, on the ONNX runtime that is in the image already.

## Its parts

| Part | Runs as | What it does |
| --- | --- | --- |
| `mask serve`, the helper | root, once for each who asks | Keeps the faces and switches, decides, locks out, checks the password, edits the login files. Never opens a camera or a model |
| `mask scan`, the scanner | `anarchy-mask`, for the helper alone | Opens the camera, runs the models and says what they see. No network, no files, and never told who is stored |
| `pam_mask.so` | Whoever asks for a password | Asks for a face in `sudo`, prompts and the login, before the password's own lines. Whatever goes wrong in it, the password is asked for |
| `mask ask` | The user | Sends one question to the helper, for the lock screen, Settings and commands |

systemd starts the first two for a question and they are gone with its answer, so nothing runs in between. When whoever asked goes away, the camera stops.

What is said between them is in [`src/wire.rs`](src/wire.rs), every rule on whom to let in in [`src/decide.rs`](src/decide.rs), and what a program may ask for in [`src/broker.rs`](src/broker.rs).

## What it keeps

Numbers, 128 for each of about twenty views of a face, sealed by systemd with the computer's security chip and its own key, in `/var/lib/anarchy/mask`. No picture is ever written down or leaves the scanner.

## How sure it is

Measured with `examples/measure.rs` on 4,416 pictures of 2,040 people from [Labeled Faces in the Wild](https://vis-www.cs.umass.edu/lfw/), comparing every picture with every other:

| A picture counts as the same person from | Pairs of different people | Pairs of the same person missed |
| --- | --- | --- |
| 0.363, what the model's makers suggest | 1 in 690 | 0.1% |
| 0.50 | 1 in 120,000 | 1.6% |
| **0.60, for the lock screen** | none in 9.7 million | 10% |
| **0.64, for `sudo`, prompts and the login, with a webcam** | none in 9.7 million | 20% |

Counted as they are labeled, 22 pairs are above 0.60. In all of them the set has one person under two names, or a picture under the wrong one. The nearest two people really are, brothers, came to 0.588. A miss costs little: these are press photos years apart, one against one, where the camera sees eight frames of someone it has seen from twenty sides.

What this doesn't measure is a good photo, a video or a mask. On a webcam only the photo check stands against them, and it is a guess. An infrared camera is far harder to fool, but nobody has tried this on one yet, so there it is experimental.

With a fingerprint or a security key set up as well, that is asked for first and the face after it: a touch's own line would otherwise keep waiting once the password was typed. The lock screen takes whichever comes first.

A program that runs as the user can ask `sudo` and press Enter by itself while its owner sits at the camera. No face check can tell, which is one reason why everything but the lock screen is off until it is turned on.

## Building and trying

```bash
cargo build --release --workspace
cargo test --workspace
```

The tests need no camera and no models. `mask scan --folder <pictures> --models <models>` takes a folder of JPEG pictures for a camera, over and over, which is how `sudo` and the login are tried in a container or a virtual machine. `data/models/URLS` says where the models are.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE), and those of the models in [data/models](data/models/SOURCES).
