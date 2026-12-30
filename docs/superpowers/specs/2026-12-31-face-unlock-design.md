# Face Unlock

Look at the screen instead of typing the password. The engine is taken from [`palprateek/omafaze`](https://github.com/palprateek/omafaze) (Rust, MIT), itself a port of [`L0adn9/omaFace`](https://github.com/L0adn9/omaFace) (MIT). What it plugs into is Anarchy's own: the lock screen, the prompt, the setup and Settings are all in this repository, so nothing has to be patched on a running system.

It is off until set up, and **the password always works, everywhere**.

## What it opens depends on the camera

| | Infrared camera, as for Windows Hello | Ordinary webcam |
| --- | --- | --- |
| Lock screen | On | On, stricter |
| Prompts for approving something | Can be turned on | Password |
| `sudo` | Can be turned on | Password |
| Login after a restart | Can be turned on | Password |

An infrared camera sees a face lit by its own light, in the dark too, and a photo or a screen looks wrong to it. A webcam sees only a picture. The checks for photos and videos are models that guess, and a good fake can pass, so with a webcam a face opens the lock screen and never gives administrator rights. Setup says this in plain words. The original allows a webcam everywhere; that is changed on purpose.

Login after a restart comes with a second warning: a face can't unlock the saved passwords (the keyring), so apps ask for the password after all.

## How it is used

- **Lock screen.** It looks when someone comes back: a key, the mouse, or the lid. Not right after locking, and never while nobody is there. The symbol under the field looks about while it looks, becomes a tick when it is you, and turns red with the reason when not: "Not recognized", "Eyes closed", "Look at the screen", "Too dark", "Camera in use". Typing works all along and stops the camera.
- **Prompts.** Nothing is ever approved by just sitting there. The prompt first shows what is asked, and looks only after Enter or a click on the symbol.
- **`sudo`.** "Press Enter and look at the camera, or type your password". Enter looks, any other key is the password's first.
- **Setup.** Full screen, like the fingerprint's: a ring fills while the head turns, and a head made of dots turns with it. The camera's own picture is not shown by default. It ends with a real try. It needs the password.
- Up to three looks, such as with glasses.

## What Omafaze has, and what becomes of it

| Omafaze | Anarchy |
| --- | --- |
| Finding, recognizing and following a face; infrared and webcam; both photo checks; eyes open and looking; turning the head when asked | Taken over, with its tests |
| Lock screen, login, `sudo` and prompts | The same places, within the limits above |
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

omaFace once let a stranger in (its issue 6). The answer was to accept one face only and to raise the webcam's threshold from 0.55 to 0.60. Both are kept, and before this ships it is measured here, not trusted: the numbers for strangers let in and for the owner turned away, on public test sets whose terms allow it. The strictest setting that still lets the owner in is the default. **If a webcam can't reach fewer than 1 stranger in 10,000 without being annoying, webcams are left out of the first release.**

Look-alikes and twins may get in, and Settings says so. So does everyone who can hold the computer in front of its sleeping owner, which is why open eyes are asked for; that can't be turned off for prompts and `sudo`.

## How it is built

- A folder of its own, `mask/`, after the mask on a ferret's face. To the user it is only ever "Face Unlock". GPL-3.0, with both original notices kept in `NOTICE`.
- `mask-pam` (small, waits for an answer), `mask-broker` (root, decides, never opens a camera or a model), `mask-scan` (own user, reads the camera, never sees who is stored). Of about 39,000 lines much is installer, window and patching, and goes.
- The models are 55 MB. They run on the ONNX runtime that is in the image for Jill. **Their terms are checked one by one first**: the files are MIT or Apache-2.0, but some were trained on sets meant for research, such as the one for where eyes look. One that isn't clean is replaced or left out.
- Services, users and models come with the image. Only setup changes files in `/etc/pam.d`, exactly as for fingerprints, and removing puts them back. A mistake there could lock someone out, so the password's own line is never touched, and the change is tried before it is kept.
- SELinux needs a small policy on images where it is on. Nothing is turned off for it.
- `anarchy security face` with `setup`, `add`, `try`, `check`, `remove`.
- **Settings:** Security > Unlocking gets a Face row beside Fingerprint, which opens its page: looks, what it is used for, safety. A computer without a camera doesn't show it. No hotkey, no bar icon.
- **Symbol:** its own, a small face whose eyes move and which becomes the tick, also in `anarchy.ttf`.

## Order

1. Licences of the models, and the measurements on test sets. This decides whether webcams are in.
2. The engine, trimmed and hardened, with its own tests and ours. Tried on recorded pictures, no camera needed.
3. The lock screen, which must be the new one, and setup.
4. Settings and commands.
5. Prompts and `sudo`, then login, tried in a virtual machine, never first on a real computer.

A webcam can be tried on the developer's PC. **An infrared camera can't**, as it has none: until someone tries it on one, infrared is marked experimental.

Random rounds: the scanner and helper killed at any moment, the camera pulled out, odd messages, settings broken, ten prompts at once. After each the password must work, and nothing may have opened without a face.
