# Lock screen

The lock screen gets a clock, what is playing, what is waiting, and the power buttons, and stays as fast and as safe as it is. The ideas come from [`BibekBhusal0/omarchy-better-lock`](https://github.com/BibekBhusal0/omarchy-better-lock) (MIT). It is a copy of an older Omarchy lock with parts added, so its features are built into Anarchy's own lock rather than the other way round. Its notice comes along with any code taken.

## How it looks

At rest: the time, the date, and the wallpaper, softly blurred. The password field isn't there until it is wanted.

- **Locking.** The bar's clock grows into the lock's clock. The windows are gone at the first frame, as the screen is really locked before anything moves.
- **Typing.** The first key opens the field and is already its first character. The clock moves up a little and the wallpaper blurs further. Escape, or ten seconds without a key, clears it and goes back to rest.
- **Unlocking.** The clock shrinks back into the bar, over the desktop that is already there and already takes input. Nobody waits for it.
- Everything that is on screen both before and after moves as itself. Nothing cross-fades. Reduced motion and the shell's animation setting are followed.

| Where | What | Shown |
| --- | --- | --- |
| Top middle | Clock and date | Always, unless turned off |
| Top right | Battery; Caps Lock; keyboard layout | On laptops; while on; with more than one layout |
| Middle | Password field, with the fingerprint and later the face symbol | From the first key, click or touch |
| Bottom left | What is playing: picture, title, artist, previous, play, next | While something plays or is paused |
| Bottom middle | How much is waiting | While something is |
| Bottom right | Sleep, restart, shut down | Always, unless turned off |

The middle stays free at rest, as Anarchy's wallpapers have the logo there. With several monitors, the one with the pointer has everything, and the others have the clock alone.

## What Better Lock has, and what becomes of it

| Better Lock | Anarchy |
| --- | --- |
| Clock and date, formats typed as codes | Three clocks to choose from: one line, stacked, corner. The time follows the region settings. A format of one's own stays possible in `shell.json` |
| Now playing | The same, from the media service the bar already runs |
| Sleep, restart, shut down, at one click | Restart and shut down ask for a second click within three seconds, and name what would be lost, such as an update being installed |
| Keyboard control of everything | The same: Tab and arrows to move, Enter to press. Letters always go to the password |
| Keyboard layout and Caps Lock, off by default | On, and only there when they matter. A wrong password with Caps Lock on says so |
| Dim and blur | Blurred, dimmed, plain or a solid color, all following the theme |
| Seconds until the screen goes off, and until sleep | The same, in Settings, with sleep apart for battery and plugged in |
| "Forgot password", a joke that says "Locking down" and blanks the screen | Left out: someone who really forgot it needs help, not a scare |
| Reads its settings every ten seconds | Changes arrive as events, as everywhere in the shell |
| Russian texts | Left out: Anarchy speaks English |

## What Anarchy adds

- **How much is waiting.** The number, and from which apps. Never the text, unless chosen in Settings. Off, how many, or with names; "with names" is the default.
- **A warning before locking.** The screen dims for five seconds before an idle lock. Any movement cancels it. Locking by hand is at once.
- **Session restore and Backstage know.** Backstage's away mode begins with the lock, and shutting down from here saves the session first, like shutting down from the menu.
- **The same look at login.** The login screen after a restart gets the same clock, field and power buttons, without music and notifications, as nobody is logged in yet.
- **A preview in Settings.** The page shows the lock screen as it will be, and changes with each choice.
- **Jill stays quiet** while the screen is locked, and so does dictation.

## What must not get worse

- **It locks first.** Every extra loads after the lock holds, each by itself. One that fails or hangs is left out, and the field works regardless.
- The budgets stay: 300 ms to appear the first time and 150 ms after that, held by `lock-appear-budget-test.sh`.
- What Anarchy's lock does better today stays: fingerprint states, waiting after wrong passwords, recovery when the shell dies while locked, video wallpapers, and ignoring a held key.
- Better Lock had crashed when timers fired while the screen was off. Nothing here runs a timer while the screen is off, apart from the one for sleep, and the clock wakes once a minute, only while seen.
- Nothing on the lock screen opens an app, a link or a notification. Media titles are plain text, cut to one line. Only pictures already on this computer are shown: a web address given by a player is not fetched while locked.
- A power button can be turned off, for computers in shared rooms.

## Settings

The Lock Screen page that is there gets two groups, *On the lock screen* and *While you are away*, with the screensaver below as today. They are kept in `shell.json` under `lock`. No new hotkey, menu entry or bar icon is needed.

## Order

1. The new layout with the clock, the field that opens, and the motion, with every existing lock test still passing.
2. Status, what is playing, what is waiting, and the power buttons.
3. The dimming, screen off and sleep.
4. The Settings page with its preview.
5. The login screen.

Each step is tried first in the hidden desktop, then in the preview that never really locks, and only then on a real one. Random rounds as with session restore: keys, clicks, monitors plugged in and out, players appearing and dying, the shell killed while locked. After each, the screen must still be locked and the password must still open it.
