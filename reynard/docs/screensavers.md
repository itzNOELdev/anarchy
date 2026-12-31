# Screensavers

Reynard has two kinds of screensaver behind one launcher. Terminal Effects is the native one, Burrow (`burrow/` in this repository), which animates the branding (`~/.config/reynard/branding/screensaver.png` or `.txt`, whichever is newer, or else the REYNARD lettering) and is the default. Every other is a folder holding a `Screensaver.qml`, shipped in `default/screensavers/` or kept in `~/.config/reynard/screensavers/`, where one of the user's goes ahead of a shipped one of its name. `reynard-screensaver-current` names the one in use, from `~/.local/state/reynard/current/screensaver.name`, and answers Terminal Effects when that one is gone.

## Showing one

`reynard-launch-screensaver` is what the idle service and System > Screensaver run. For Terminal Effects it execs the native binary, which decides for itself whether it may start. Options after an optional `force` are the native binary's, so any of them goes there whatever is picked, and so does the preview `reynard branding screensaver` shows, since Terminal Effects is what draws the branding. For any other it applies the same two conditions (the `screensaver-off` toggle and a locked session, unless forced), takes the lock the native binary takes, `$XDG_RUNTIME_DIR/burrow.lock`, so only one of either kind runs, and hands the name to `reynard-screensaver-run`. It falls back to the native binary when that exits 1, which is a screensaver that could not be shown, and on a machine that renders on the CPU (`reynard-hw-software-rendering`), where Qt Quick would draw every frame with llvmpipe.

`reynard-screensaver-run` copies the folder to `$XDG_RUNTIME_DIR` for as long as the screensaver is up and compiles each `*.frag` and `*.vert` beside itself with `qsb`. It then runs `default/screensavers.qml`, a Quickshell configuration of its own, which puts one overlay layer on each display under the namespace the native screensaver uses, `org.reynard.screensaver`, loads the screensaver into each at the display's size once that has settled, and quits on the first key, click, scroll or pointer movement. Quickshell has no exit status to give, so the host logs `SCREENSAVER_FAILED` for a screensaver that cannot be loaded, and the runner exits 1.

Whatever stops a screensaver finds both kinds by one `pkill -f` pattern: the native binary's path, or a command line that starts as the runner's or its host's does, so an editor with `reynard-screensaver-run` open is not taken for one. `reynard-system-lock`, the idle service and `reynard-debug-idle` each carry it.

A screensaver is code that runs as the user, as a plugin is, but in a process of its own, so one that crashes leaves the shell alone.

## Checking one

`reynard agent look screensaver <name>` runs the same host as a floating window (app id `org.reynard.screensaver-look`, which has a window rule in `default/hypr/apps/system.lua`), saves an early and a late picture, and reports the frame rate and the CPU used between the two, failing above 10% of one core. It is what the `reynard-make-screensaver` skill has an agent run, and that skill says which ways of moving things are cheap and which are not. The GPU's work is not measured.

## The contract with a screensaver

A screensaver is plain Qt Quick. Its `width` and `height` are set before it is made and never change; it is made again when a display's size does. If it declares `property var colors` it is given the theme's palette as `reynard-theme-color --all` prints it, and if it declares `property string branding`, the text in `~/.config/reynard/branding/screensaver.txt`; both arrive just after it is made. If it declares `property real time`, the host sets that to the seconds since it was shown, thirty times a second or as often as its `property int fps` says, up to 60. A window is drawn again only when something in it changes, so that is also the rate the GPU draws at, whatever the display refreshes at. A shader is referenced by its source name with `.qsb` added.
