# Face Unlock

Look at the screen instead of typing the password. The engine is taken from [`palprateek/omafaze`](https://github.com/palprateek/omafaze) (Rust, MIT), itself a port of [`L0adn9/omaFace`](https://github.com/L0adn9/omaFace) (MIT). What it plugs into is Anarchy's own: the lock screen, the prompt, the setup and Settings are all in this repository, so nothing has to be patched on a running system.

It is off until set up, and **the password always works, everywhere**.

## Every camera can do everything

| | Infrared camera, as for Windows Hello | Ordinary webcam |
| --- | --- | --- |
| Lock screen | On | On |
| Prompts for approving something | Can be turned on | Can be turned on with Poker Face |
| `sudo` | Can be turned on | Can be turned on with Poker Face |
| Login after a restart | Can be turned on | Can be turned on with Poker Face |

Setup, several looks, the checks, the messages and the settings are the same for both. A webcam only needs some light, and a closer match.

An infrared camera sees a face lit by its own light, and a photo or a screen looks wrong to it. A webcam sees only a picture. The checks for photos and videos are models that guess, and a good fake can pass.

## Poker Face

What lets a webcam approve things, as Daredevil does for commands in session restore. Off until turned on, in Settings or with `anarchy security face poker on`. It needs the password, not a face, and first says what can happen:

> An ordinary webcam only sees a picture. A good photo, a video, or somebody who looks like you may pass. Whoever does could install or remove anything on this computer, read, change or delete every file, and log in as you, even after a restart.

- "Keep it off" is the button that is chosen.
- It turns nothing on by itself: it makes the three switches available.
- The photo and video checks, open eyes, lockout and the password now and then stay on with it.
- Turning it off turns the three off at once. So does changing to another webcam. A computer with an infrared camera doesn't show it.
- The root helper keeps and enforces it, so no program of the user's can turn it on by writing to a settings file.

Login after a restart comes with a warning of its own, for every camera: a face can't unlock the saved passwords (the keyring), so apps ask for the password after all.

## How it is used

- **Lock screen.** It looks when someone comes back: a key, the mouse, or the lid. Not right after locking, and never while nobody is there. The symbol sits in the password field: two eyes that look about, find you and unlock, or go flat and red, with the reason in the field: "Not recognized", "Eyes closed", "Look at the screen", "Too dark", "Camera in use". Typing works all along and stops the camera.
- **Prompts.** Nothing is ever approved by just sitting there. The prompt first shows what is asked, and looks only after Enter or a click on the symbol.
- **`sudo`.** "Press Enter and look at the camera, or type your password". Enter looks, any other key is the password's first.
- **Setup.** Full screen, like the fingerprint's, and drawn as described below. A ring fills while the head turns, and the head on the screen turns with it. The camera's own picture is not shown. It ends with a real try. It needs the password.
- Up to three looks, such as with glasses.

## How it is drawn

**The symbol** is two eyes between square brackets, in the text's color, with no mouth and nothing else.

| | Eyes | Brackets |
| --- | --- | --- |
| Waiting | Open, dimmed | Still |
| Looking | Glance about, with a quick move, a moment there, and a blink now and then | Still |
| Found you | Straight at you, and wider | Close in on them |
| Unlocked | Happy arcs | Let go |
| Not you | Two flat lines, all in red | Still |
| Asleep | Shut, dimmed | Still |

It moves only while the camera looks, and each change takes at most 300 ms. Found and unlocked follow what really happens and never hold up the unlocking. It is readable from 16 pixels on. With reduced motion the eyes stay still, and the states change at once.

**Setup** shows a ferret's head from Jill's family, on a round piece of paper with a ring around it that fills. It is made of the very shapes of `jill/Figure.js`, laid around a solid head and turned with it, so the nose, the eyes and the ears each move as far as they would on a real one. It follows the angle of the user's head, its eyes a little ahead, and blinks. When the ring is full it is pleased, and a tick appears at the ring. Its colors are Jill's, from the theme. It needs no model and no shader, and is drawn only while setup is open.

## What Omafaze has, and what becomes of it

| Omafaze | Anarchy |
| --- | --- |
| Finding, recognizing and following a face; infrared and webcam; both photo checks; eyes open and looking; turning the head when asked | Taken over, with its tests |
| Lock screen, login, `sudo` and prompts | The same places |
| A small root helper that decides, and a separate scanner with no network and no rights but the camera's | Taken over. Neither runs while nothing is asked |
| Faces kept as numbers, sealed with the TPM | The same. Without a TPM, readable by root alone, and Settings says so |
| Lockout after 5 failed infrared or 3 webcam scans, for 5 minutes | The same, until the password is used or the time is over |
| Password asked for every 7 days | The same |
| One face only | The same: with two faces in the picture, nothing opens |
| Improving noisy cameras, turning the picture | The same, off until needed |
| Bar widget, settings window, update check, installer, changing QML files on the system | Left out. Settings has a page, and the image brings updates |
| Its own PIN at login | Left out: the password is there |
| Snapdragon and libcamera add-ons | Left out: Anarchy is x86_64 only. Laptops whose camera works only through libcamera come later, if at all |
| `doctor` | `anarchy security face check` |

## What Anarchy adds

- **Only real cameras.** Omafaze takes any video device that isn't named otherwise. Here the device must be on a real USB or PCI bus, which leaves out OBS's virtual camera, `v4l2loopback` and phone relays. The camera used for setup is the one accepted afterwards. A USB device can still pretend to be a camera, so another one never gets in on its name alone.
- **Backstage and calls.** A camera that an app is using is left to it: the field says "Camera in use" and the password is asked for. An app is never made to give it up.
- **Fingerprint and face together.** Both work at once, and the first that succeeds opens.
- **Lid closed, SSH, another user's session:** no face, straight to the password.
- **A light that can't be missed.** Whenever the camera looks, the symbol is on screen.
- **Remove everything** in one step: faces, settings and the lines in the login files.

## The risk that is known

omaFace once let a stranger in (its issue 6). The answer was to accept one face only and to raise the webcam's threshold from 0.55 to 0.60. Both are kept, and before this ships it is measured here, not trusted: the numbers for strangers let in and for the owner turned away, on public test sets whose terms allow it. The strictest setting that still lets the owner in is the default, and what was measured for each kind of camera is in the manual and behind Poker Face's warning. A webcam that does worse than 1 stranger in 10,000 is still supported, and the lock screen's switch then says so too.

Look-alikes and twins may get in, and Settings says so. So does everyone who can hold the computer in front of its sleeping owner, which is why open eyes are asked for; that can't be turned off for prompts and `sudo`.

## How it is built

- A folder of its own, `mask/`, after the mask on a ferret's face. To the user it is only ever "Face Unlock". GPL-3.0, with both original notices kept in `NOTICE`.
- `mask-pam` (small, waits for an answer), `mask-broker` (root, decides, never opens a camera or a model), `mask-scan` (own user, reads the camera, never sees who is stored). Of about 39,000 lines much is installer, window and patching, and goes.
- The models are 55 MB. They run on the ONNX runtime that is in the image for Jill. **Their terms are checked one by one first**: the files are MIT or Apache-2.0, but some were trained on sets meant for research, such as the one for where eyes look. One that isn't clean is replaced or left out.
- Services, users and models come with the image. Only setup changes files in `/etc/pam.d`, exactly as for fingerprints, and removing puts them back. A mistake there could lock someone out, so the password's own line is never touched, and the change is tried before it is kept.
- SELinux needs a small policy on images where it is on. Nothing is turned off for it.
- `anarchy security face` with `setup`, `add`, `try`, `check`, `remove` and `poker`.
- **Settings:** Security > Unlocking gets a Face row beside Fingerprint, which opens its page: looks, what it is used for, safety with Poker Face. A computer without a camera doesn't show it. No hotkey, no bar icon.
- **Symbol:** its own, the eyes between brackets, also in `anarchy.ttf`.

## Order

1. Licences of the models, and the measurements on test sets. This sets how close a match has to be.
2. The engine, trimmed and hardened, with its own tests and ours. Tried on recorded pictures, no camera needed.
3. The lock screen, which must be the new one, and setup.
4. Settings and commands.
5. Prompts, `sudo` and Poker Face, then login, tried in a virtual machine, never first on a real computer.

A webcam can be tried on the developer's PC. **An infrared camera can't**, as it has none: until someone tries it on one, infrared is marked experimental.

Random rounds: the scanner and helper killed at any moment, the camera pulled out, odd messages, settings broken, ten prompts at once. After each the password must work, and nothing may have opened without a face.
