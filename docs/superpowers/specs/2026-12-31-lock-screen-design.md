# Lock screen

A clock above the password, a hint below it, music at the bottom left, and the keyboard layout and power at the bottom right: something of Windows 11, something of macOS, in Anarchy's calm way. The ideas come from [`BibekBhusal0/omarchy-better-lock`](https://github.com/BibekBhusal0/omarchy-better-lock) (MIT). It is a copy of an older Omarchy lock with parts added, so its features are built into Anarchy's own lock rather than the other way round. Its notice comes along with any code taken.

## How it looks

Everything has its place from the first frame and stays there.

| Where | What |
| --- | --- |
| Middle, above | The time, and the date under it |
| Middle | The password field, with the fingerprint and later the face symbol inside it at the right |
| Under the field | "Forgot password?", when a hint has been set |
| Bottom left | What is playing: picture, title, artist, previous, play, next. Only while there is something |
| Bottom right | The keyboard layout, when there is more than one, and beside it the power button |
| Behind | The wallpaper, blurred and dimmed |

Nothing else is on it. With several monitors, the one with the pointer has everything and the others have the clock.

## How it moves

- **Locking and unlocking fade**, in about a quarter of a second. Nothing flies, grows out of the bar, or slides.
- **The two buttons open where they stand**: the button's own shape grows into its list, and back. One is open at a time. Escape or a click elsewhere closes it.
- "Forgot password?" becomes the hint in the same place.
- What the field has to say, such as "Checking…" or "Wrong. Caps Lock is on", is said inside it, so nothing is pushed aside. The small shake after a wrong password goes; the red border and the words stay.
- Reduced motion and the shell's animation setting are followed.

Hyprland can keep the desktop visible beneath a lock that already holds (`misc:session_lock_xray`), which makes a true fade possible without locking later. It is on only during the fade, and a watch in the shell's lock turns it off if the fade does not end. If a trial shows a window could stay visible, or that locking gets slower, the lock appears over the wallpaper alone and only its own parts fade.

## Forgot password

A hint of one's own, as in Windows, written in Settings. A click shows it.

- Without a hint, the line isn't there.
- Settings says that anybody at the computer can read it.
- When the password is next typed correctly and the hint contains it, the hint is removed and a notification says why. This happens in memory, and the password is not kept.
- Better Lock's joke, which says "Locking down" and blanks the screen, is left out.

## Power

Sleep, Log out, Restart, Shut down, in one list, so no single click ends anything. Restarting and shutting down save the session first, like doing so from the menu, and say so when an update is being installed. The button can be turned off, for shared rooms.

## What Better Lock has, and what becomes of it

| Better Lock | Anarchy |
| --- | --- |
| Clock and date | The same, following the region settings; a format of one's own in `shell.json` |
| Now playing | The same, from the media service the bar already runs |
| Three power buttons | One button with a list |
| Keyboard layout, only shown | A list to choose from |
| Caps Lock | A sign in the field while it is on |
| Keyboard control | The same: Tab and arrows to move, Enter to press, letters always go to the password |
| Dim and blur | The same, adjustable |
| Seconds until the screen goes off, and until sleep | The same, in Settings |
| "Forgot password" joke | The hint |
| Reads its settings every ten seconds | Changes arrive as events |
| Russian texts | Left out: Anarchy speaks English |

The login screen after a restart gets the same look, without music and the hint, as nobody is logged in yet.

## What must not get worse

- **It locks first.** Every extra loads after the lock holds, each by itself. One that fails or hangs is left out, and the field works regardless. Keys typed during the fade count.
- The budgets stay: 300 ms to appear the first time and 150 ms after that, held by `lock-appear-budget-test.sh`.
- What Anarchy's lock does better today stays: fingerprint states, waiting after wrong passwords, recovery when the shell dies while locked, video wallpapers, and ignoring a held key.
- Better Lock had crashed when timers fired while the screen was off. Nothing here runs a timer while the screen is off, apart from the one for sleep, and the clock wakes once a minute, only while seen.
- Nothing on it opens an app or a link. Media titles are plain text on one line. A picture at a web address is not fetched while locked.
- Changing the layout here changes it for the desktop too, and a password that can't be typed in the new one can always be reached by changing back.

## Settings

The Lock Screen page that is there gets the hint, a switch each for music, layout and power, the blur, and the times for screen off and sleep. The screensaver stays as it is. They are kept in `shell.json` under `lock`. No new hotkey, menu entry or bar icon.

## Order

1. The layout with clock and hint, and the fades, with every existing lock test still passing.
2. Music, keyboard layout and power.
3. Screen off, sleep, and the Settings page.
4. The login screen.

Each step is tried first in the hidden desktop, then in the preview that never really locks, and only then on a real one. Random rounds as with session restore: keys, clicks, monitors plugged in and out, players appearing and dying, the shell killed while locked and in the middle of a fade. After each, the screen must still be locked, no window may be visible, and the password must still open it.
