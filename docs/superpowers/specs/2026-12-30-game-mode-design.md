# Game Mode

One switch that gives a game as much of the PC as possible, and puts everything back when it is turned off. The idea came from `YassineSawahi/omarchy-gamemode`, which closes big apps to free memory; none of its code is used.

## Rules

- **Saved settings are never changed.** Game mode is a layer on top of them. Turning it off uncovers what was there, so dictation that was off before stays off after.
- **The user's own changes win.** Something turned back on during game mode stays on, and game mode does not touch it again when it ends.
- **It cannot get stuck.** Its state lives in `$XDG_RUNTIME_DIR`, and services are stopped, never disabled, so a restart always ends it. A crash halfway through turning on or off leaves a state that turning it off still restores.
- **Game mode closes and freezes nothing.** Freezing is [Backstage](2026-12-30-backstage-design.md)'s, a separate feature with its own settings; an app the user already has paused there goes on doing so.
- **Everything earns its place.** Each part is measured with game mode off and on: average frame rate, the slowest 1% of frames, and free memory. What does not measurably help is cut.
- No password prompts, and no polling.

## What it turns off

| Part | In game mode |
| --- | --- |
| Blur, transparency, shadows | Off; every window is solid |
| Animations | Off in Hyprland, the shell and Anarchy's apps, melting icons and cursor included |
| Dictation | Stopped and unloaded |
| Jill | Stopped, "Hey Jill" included; tasks she missed run when she is back |
| Video wallpaper | A still picture |
| Ollama | Loaded models are unloaded through its API |
| Notifications | Silenced, except urgent ones |
| Idle | The screen stays awake, as controllers may not count as activity |
| Power | Performance while plugged in, held rather than set, so the remembered profile is unchanged |

Left running: sound, network, Bluetooth, screen recording, reminders, input methods, locking on sleep, crash messages, containers and every open app.

## What it gives the game

- **Backstage is the engine**, and is built first. Game mode asks it for a hold: background apps at its Slowed level, the fast cores for the game, and priority and protected memory for it. Game mode sets none of these itself, and never asks for an app to be paused.
- **Fast cores.** On processors with fast and slow cores, background apps are held to the slow ones with `AllowedCPUs` on their systemd units. The game, the compositor and sound are not. Nothing moves on processors with one kind of core.
- **Always full speed.** Apps the user marks, such as a voice chat or a recorder, are never moved or given less.
- **First call.** The game's unit gets a higher CPU weight and protected memory, so background apps are swapped out first.
- **Direct scanout** for fullscreen games, where the graphics setup allows it.
- **The dedicated GPU** for games on laptops where Cardwire is in smart mode, without launch options.
- **A sleeping desktop.** The bar, dock and widgets stop updating while a game is fullscreen, and catch up when it is not.
- **`ntsync`**, for Wine and Proton, is loaded only by Mink's gx images today. The fix belongs in Mink, for every image.

## Switches, off by default

- Turn on when a game starts, and off when it closes. It only ends a game mode it started itself.
- Tearing, and variable refresh rate. Both are off in Anarchy because they froze games or blanked screens on some Intel and AMD setups, so turning one on asks "keep this?" and goes back by itself after 15 seconds.

## Where it is

- `anarchy toggle gamemode [toggle|on|off|status]`
- Trigger > Toggle in the menu
- `Super + Ctrl + G`, a default like any other hotkey
- A bar indicator while it is on, and a summary of what was stopped and freed
- A Settings page for what it includes, the apps kept at full speed, and the switches above
- The MangoHud overlay on a key, where MangoHud is installed

## Left out

Overclocking, turning off security mitigations, dropping the memory cache, and switching the scheduler (`scx_loader` asks for an administrator's password).

## Order

1. The switch: everything under "What it turns off", with restoring, the menu entry, hotkey and indicator.
2. Cores, priority, memory, direct scanout and the GPU, each measured.
3. The sleeping desktop, Settings page, automatic start, display switches, overlay and summary.

## How it fits today's code

Worked out by reading the code, and not built or tried yet.

- **State.** One file, `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/anarchy-game-mode`, lists the parts game mode is holding. A new session has a new signature, so it never sees an old file. Turning one part back on takes that part off the list, which is how the user's own changes win.
- **Services.** What was stopped is written to a second file before it is stopped. The user's systemd can outlive a logout, so a login that finds that file starts those services again. Services the user has turned off since then stay off.
- **Effects.** Loaded last in `default/hypr/toggles.lua`, after the user's own config. Opacity also has to be settled early in `helpers.lua`, where `o.mode_opacity` is chosen.
- **Shell.** Silencing and staying awake are held beside the user's own Do Not Disturb and Stay Awake, never written to them. The shell is told over IPC and reads the file when it starts.
- **Dictation and Jill.** Their keys are unbound while they are held, and `anarchy-dictation` must not start the service again. Jill's scheduled timers are stopped with her.
- **Video wallpaper.** Stopping `peltd` could leave a black background, as the shell draws nothing behind a video. Pausing it keeps the last frame but not the memory, so freeing that needs a still from the shell first.
- **Power.** `powerprofilesctl launch` holds Performance without changing the remembered profile.
