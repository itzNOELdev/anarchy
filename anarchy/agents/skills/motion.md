# Motion

Read this before adding or changing any animation in `shell/`: a panel, popup, notification, button, list or anything else that moves, fades or resizes. The rules are adapted from Emil Kowalski's animation skills (https://github.com/emilkowalski/skills) to Qt Quick and to choices Anarchy has made; where the two differ, follow this file.

Every animation needs a reason: it shows where something came from or went, it confirms an input, or it keeps a change from jumping. "It looks nice" on something seen many times a day is not a reason. Verify every motion change frame by frame as described in [`visual-verification.md`](visual-verification.md).

## Should it animate

- Every surface that opens and closes phases in and out: a fade with a tiny grow, faster on the way out, so nothing snaps onto the screen. That is all it gets: no slides, no stagger, no bounce.
- Nothing waits for it. The menu, launcher, pickers and dialogs take keys and clicks from their first frame, and give the keyboard back the moment they close.
- What changes inside something already open doesn't replay it: a new volume in an open OSD, a search or a submenu in the menu. The menu's top edge stays where it was when the search started, and the card glides to the height of what it now holds.
- A keystroke that acts and is done jumps: dismissing the newest notification, dismissing all, invoking the newest. They pass `instant` through `closeToasts()` in `shell/plugins/notifications/Service.qml`.
- Inside something the user stays and watches, keys get the same motion as the pointer: panels opened or closed by hotkey grow and fade like a click, and notification keyboard mode closes the selected card with its normal exit. There the motion shows where things went.
- Hover effects seen constantly stay small and quick, or don't animate.

## Tokens

- Every duration goes through `Style.duration(ms)`. It returns 0 when `anarchy toggle animations` has turned Hyprland's animations off, which is how the shell honours reduced motion. A bare `duration: 150` keeps animating after that, so don't write one; `test/shell.d/motion-test.sh` fails on it. A looping animation also needs `running: ... && !Style.reduceMotion`, or its zero-length steps spin the CPU.
- Movement and entrances use `Style.easeOut`, a strong ease-out (`cubic-bezier(0.23, 1, 0.32, 1)`) passed as `easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut`. A large thing already on screen that turns into another, such as the desktop into its tile in the overview, uses `Style.easeInOut`, because a strong ease-out makes it snap. Plain fades may use `Easing.OutCubic`, and hover colour changes `Easing.InOutQuad`.
- Never an ease-in curve on UI: it starts slowest at the moment the eye is on it. No overshoot or bounce.
- Never `Easing.Linear` except for constant motion such as a spinner.

## Durations

- Every panel, popup, dropdown, dialog, context menu and overlay opens and closes at one pace, set in `default/anarchy/motion.toml` (100ms and 80ms) and overridden under `[motion]` in the theme's or the user's `shell.toml` (`anarchy motion`): `Style.duration(Style.openDuration)` and `Style.duration(Style.closeDuration)`, growing from `Style.closedScale`. Don't write the numbers out. Hyprland's fades of the overlays, and its own opening and closing of app windows (`window-open` and `window-close`), read the same files in `default/hypr/motion.lua`, and Anarchy's apps in their own theme code.
- Overlays (the menu, apps grid, pickers, OSD) are faded by Hyprland's `fadeLayersIn` and `fadeLayersOut` in `default/hypr/motion.lua`, for the same two times.
- Notifications travel and push each other along, so they take longer: they arrive in 250ms and leave in 200ms.
- Other UI motion stays under 300ms, and whatever leaves goes faster than it came.
- Text fading out under something fading in takes half the time of the fade in, or the two texts show at once.
- Press feedback is 160ms.

## Patterns already in the shell

Build on these rather than writing a new open/close animation:

- `shell/Ui/OverlayWindow.qml` - full-screen overlays. They unmap the moment they close and Hyprland fades their last frame, so a search clearing or a card re-centering behind the close is never seen. A new overlay adds its namespace to the fade rule in `default/hypr/apps/anarchy-shell.lua` and sets `scale: panel.entranceScale` on its card, never on the scrim, whose edges would show. A capture started from an overlay has to wait for the fade, as `runAction()` in the menu does.
- `shell/Ui/KeyboardPanel.qml` - panels grow from `Style.closedScale` (0.98) out of the point on their bar-facing edge nearest the icon they hang from (`growOrigin`), and fade. Switching between two panels in the same bar section morphs one card from the old place and size to the new (`morphFromLastCard`, `bar.popoutCardFor()`); across sections the old card fades and the new one grows in fresh. Content that arrives after opening, like a Wi-Fi scan, grows the card through `drawnHeight` and the card crops the new rows meanwhile.
- `shell/Ui/PopupCard.qml` - the same grow and fade for tray and media popups.
- `shell/Ui/PhasedPopup.qml` - the same for dropdowns and other `Popup`s. Read `engaged`, not `opened`, and take focus in `onEngagedChanged`: Qt sets `opened` and hands focus over only once a transition ends, which would swallow the first keys.
- `shell/Ui/ConfirmDialog.qml` and the dock's menus - they hold on to what they were about until they have faded out, and take no input meanwhile.
- `shell/Ui/Button.qml` - a button held down scales to 0.97. The `MouseArea` takes `1 / root.scale`, so only the drawing shrinks and a press near the edge still clicks.
- `shell/Ui/Arrival.qml` - how something on the bar comes and goes: its room opens, then its mark comes out of a dot where it is to stay, and the other way round. A bar widget sets `present` instead of `visible`, takes its size from `arrival`, and gives its button `arrival: root.arrival` and `anchors.fill: root.arrival`. What is there at login is simply there.
- `shell/Ui/MeltingGlyph.qml` - a glyph turns into the next one by its outline, and goes on from whatever it looks like when it changes again. Every `BarIconButton` does it by itself, and a `WidgetButton` with `melts: true`. For an icon or a digit that changes shape, not for text that is read.
- `shell/plugins/notifications/Service.qml` - one scene clock for the whole deck. A change snapshots where every card is now and retargets from there, so a move interrupted by another never jumps. A Behavior per card would restart from scratch on every retarget.

## Pitfalls

- Never scale from 0. Start at `Style.closedScale` with opacity 0.
- Scaling an item scales its `MouseArea` too; undo it on the hit area, as `Button` does.
- Animating height while content lays out to that height reflows every frame. Size the content to its final height and crop it with `clip` while the frame catches up.
- A `Behavior` that must not run for one particular change (a morph, a keyboard jump) needs its `enabled` condition true before the value changes. A flag set in `onOpenChanged` can be too late, because bindings may update first; use a binding that is already true, like `KeyboardPanel.takingOver`.
- A whole-shell flag that zeroes `Style.duration()` cuts short unrelated animations already running. Keep instant paths local, like `closeToasts(..., instant)`.
