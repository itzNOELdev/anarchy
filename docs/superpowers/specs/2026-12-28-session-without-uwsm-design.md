# A session without uwsm

Agreed 2026-12-28, to be built after Atlas (`2026-12-28-atlas-canvas-design.md`); step 1 may go in between. A port of Omarchy's `2af05b70b` (#22226, 2026-12-13), which replaced uwsm with systemd user units, a session script and an app launcher.

## Why

uwsm is maintained and works. Anarchy needs little of what it does, and Omarchy's later changes assume their own session, so staying on uwsm makes each port harder. The speed gained is small, measured on a Legion Pro 5 with uwsm 0.27.3:

| | uwsm | Without it |
| --- | --- | --- |
| Starting an app | 32 to 37 ms with `uwsm-app` | 19 to 23 ms with a plain `systemd-run --scope`, before the launcher's own script |
| Memory | 27 MB for its Python app daemon | None |
| Login | Its environment step takes 0.12 s | Some of that; not measured |

The risk is a login that fails or a logout that hangs. Omarchy's change touched 92 files.

## Steps

1. **The launcher.** Port `omarchy-launch-app` as `anarchy-launch-app` and use it wherever `uwsm-app` is called: the `anarchy-launch-*` commands, the installers, `anarchy-restart-app`, `anarchy-software-progress`, `anarchy-toggle-nightlight`, `default/hypr/helpers.lua` and the shell's app library. uwsm still runs the session. `anarchy-crash-watch`, `anarchy-menu-keybindings` and `anarchy-agent-resume` read uwsm's unit names, command or pipes and change with it. Measure app starts before and after.
2. **The session.** Port the session units and `omarchy-system-session`, fitted to `default/splash/login-session`, greetd, Rouse and Tiny mode. `anarchy-system logout` stops the new units.
3. **Their later fixes.** Known so far: `40f8423a3` (the session class for greetd) and `a29e75b7b` (mouse cursors). Look again on the day: `git log 2af05b70b..upstream -- <the ported files>`.
4. **The environment folder.** `~/.config/uwsm/env.d/` becomes `~/.config/anarchy/env.d/`, including `51-anarchy-region`, and `default/uwsm/` moves with it.
5. **Remove uwsm** from the image, the tests (21 files name it), `AGENTS.md`, the manual and the agent skill.

## Different from Omarchy

- No code for upgrading a running uwsm session: an image switches at a restart, and Anarchy is in alpha.
- Our own environment folder, with no fallback to uwsm's.
- Any other change needs a bug that can be reproduced or a gain that can be measured.

## Checks

In a virtual machine, never on the user's own login: login, automatic login, logout and login again, restart and shutdown, Hyprland crashing, a config Hyprland refuses, the lock screen before sleep, Tiny mode, autostart apps, Flatpak apps, crash notices naming the right app, region formats, and agents resuming after login. No variable of the old session may reach the next one.

uwsm is removed only when all of these pass. The way back on a real machine is booting the previous image.
