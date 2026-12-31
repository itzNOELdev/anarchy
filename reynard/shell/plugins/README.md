# First-party plugins

These plugins ship with Reynard and are discovered by the shell at startup.
They use the same `manifest.json` contract as third-party plugins; the
only difference is that the shell flags them with `__isFirstParty: true`.
First-party non-bar plugins are enabled unless listed in `disabledPlugins[]`;
`reynard.bar` is the default bar option and becomes inactive only while another
`kind: "bar"` plugin is selected. Services and keep-loaded panels are mounted
at startup; other panels, overlays, and menus are loaded on demand.

User-installed plugins live alongside these conceptually but on disk under
`~/.config/reynard/plugins/<plugin-id>/` rather than in this directory.

| Plugin        | id                        | kinds                   | entry point                           |
|---------------|---------------------------|-------------------------|---------------------------------------|
| Bar           | `reynard.bar`             | `bar`                   | `bar/Bar.qml`                         |
| Image picker  | `reynard.image-picker`    | `overlay`               | `image-picker/ImagePicker.qml`        |
| Emojis        | `reynard.emojis`          | `overlay`               | `emojis/Emojis.qml`                   |
| Clipboard mgr | `reynard.clipboard`       | `overlay`               | `clipboard/Clipboard.qml`             |
| Reminders     | `reynard.reminders`       | `overlay`               | `reminders/ReminderFlow.qml`          |
| Reynard menu  | `reynard.menu`            | `menu`, `bar-widget`    | `menu/Menu.qml`, `menu/BarWidget.qml` |
| Notifications | `reynard.notifications`   | `service`               | `notifications/Service.qml`           |
| Audio         | `reynard.audio`           | `bar-widget`            | `panels/audio/Panel.qml`              |
| Shure MV7+    | `reynard.mv7plus`         | `bar-widget`            | `panels/mv7plus/Panel.qml`            |
| Bluetooth     | `reynard.bluetooth`       | `bar-widget`            | `panels/bluetooth/Panel.qml`          |
| Clock         | `reynard.clock`           | `bar-widget`            | `panels/clock/BarWidget.qml`          |
| Elsewhen      | `reynard.elsewhen`        | `bar-widget`            | `panels/elsewhen/Panel.qml`           |
| Monitor       | `reynard.monitor`         | `bar-widget`            | `panels/monitor/Panel.qml`            |
| Network       | `reynard.network`         | `bar-widget`            | `panels/network/Panel.qml`            |
| Power         | `reynard.power`           | `bar-widget`            | `panels/power/Panel.qml`              |
| Tailscale     | `reynard.tailscale`       | `bar-widget`            | `panels/tailscale/Panel.qml`          |
| Sniff         | `reynard.sniff`           | `bar-widget`            | `panels/sniff/BarWidget.qml`          |
| Hob           | `reynard.hob`             | `bar-widget`            | `panels/hob/ControlCenter.qml`        |
| Agents   | `reynard.agents`     | `bar-widget`            | `agents/Panel.qml`               |
| Weather       | `reynard.weather`         | `bar-widget`            | `panels/weather/BarWidget.qml`        |
| Media         | `reynard.media`           | `service`, `bar-widget` | `services/media/Service.qml`, `services/media/BarWidget.qml` |
| Battery       | `reynard.battery`         | `service`               | `services/battery/Service.qml`        |
| Idle          | `reynard.idle`            | `service`               | `services/idle/Service.qml`           |
| Night light   | `reynard.nightlight`      | `service`               | `services/nightlight/Service.qml`     |
| System update | `reynard.system-update`   | `service`, `bar-widget` | `services/system-update/Service.qml`, `services/system-update/BarWidget.qml` |
| Remote session | `reynard.remote-session` | `service`               | `services/remote-session/Service.qml` |
| Lock screen   | `reynard.lock`            | `service`               | `lock/Service.qml`                    |
| Fingerprint   | `reynard.fingerprint`     | `panel`                 | `panels/fingerprint/Panel.qml`        |
| Face Unlock   | `reynard.face`            | `panel`                 | `panels/face/Panel.qml`               |
| OSD           | `reynard.osd`             | `panel`                 | `osd/Osd.qml`                         |
| Polkit agent  | `reynard.polkit`          | `service`               | `polkit/PolkitAgent.qml`              |
| Dock          | `reynard.dock`            | `service`               | `dock/Dock.qml`                       |

First-party bar-only widgets also carry manifests next to their QML files,
e.g. `bar/widgets/Workspaces.manifest.json`. Rich popup widgets live in their
own plugin directories, each with its own `manifest.json`.

## Bar

The built-in status bar and default full-bar option. Layout lives in the
top-level `bar:` subtree of `~/.config/reynard/shell.json` (with the shell
providing [`config/reynard/shell.json`](../../config/reynard/shell.json) when
the user has no file). See [`bar/README.md`](bar/README.md) for the widget catalogue
and customization schema.

## Image picker

Fullscreen image-grid selector overlay. Used by `reynard-menu-images` and any
other caller that wants to present a directory of images with previews.

Two ways to drive it:

- Shell-level summon: `reynard-shell shell summon reynard.image-picker '<jsonPayload>'`.
  The payload can carry `imageDirs`, `imageRows`, `selectedImage`,
  `selectionFile`, `doneFile`, `showLabels`, `filterable`. Best for
  in-shell callers that already speak JSON.
- Direct IPC target: `reynard-shell image-selector open <imageDirs> <imageRowsB64> <selectedImage> <selectionFile> <doneFile> <showLabels> <filterable>`.
  Positional args; `imageRowsB64` is base64-encoded so embedded newlines /
  tabs survive the bash argv handoff. This is what `reynard-menu-images`
  uses. Colors come from the central shell theme singleton; there is no
  per-call override surface.

The theme picker is the same overlay with a payload of `{"source":"themes"}`,
which is what the menu and `reynard-theme-switcher` send: it reads its own rows,
shows each theme's icons and colors, and lets a user-installed theme be deleted.

The selection round-trip remains file-based: callers create a private
temp directory (`mktemp -d`) for `selection_file` and `done_file`, pass
the paths, and poll `done_file` for existence. The plugin writes the chosen path into
`selection_file` and touches `done_file` when it's done. `cancel` IPC
clears it without writing a selection.

The plugin has `keepLoaded: true` so the layer-shell window survives
between summons within a single shell session.

The carousel renders only the slices that fit on the screen plus one prefetch slice per side, capped at 33 cards. It preserves overlapping delegates during navigation, decodes images asynchronously at card size, and loads the selected preview before its neighbors. Lazy thumbnail preparation runs below normal CPU and I/O priority in one shared worker pool per image list: one worker on single/dual-core machines and at most two on larger machines. Opening and navigating the picker does not wait for that queue to finish.

## Lock screen

Session-lock surface using Quickshell's native `WlSessionLock` and two
separate PAM services: `reynard-lock-password` for password auth and,
only when fingerprints are enrolled, `reynard-lock-fingerprint` for
fingerprint auth. It mirrors the previous lock screen field dimensions,
colors, blurred wallpaper, placeholder, and Hyprland-driven corners.
The plugin sets `keepLoaded: true` so a plugin hot-reload (for example
an installed bar widget changing on disk) does not destroy the lock
client while Hyprland still holds the session lock.

## Fingerprint

Full-screen fingerprint setup, summoned by `reynard-security-fingerprint`: a fingerprint on a darkened scrim whose ridges light up as the touches come in, over one status line. It opens and signs off on a scratchy transmission. The panel registers the next free finger by running `reynard-setup-security-fingerprint-enroll` through `pkexec`, which installs the packages, enrolls, asks for a verifying touch and sets up PAM for sudo, polkit and the lock screen, printing one event per line; `EnrollmentModel.js` validates those lines. A failure one line can't explain closes the panel and opens the run's log (`~/.local/state/reynard/fingerprint.log`) in a floating terminal, and a reader its platform keeps off hands over to `reynard-security-fingerprint --terminal`. Summon it with `{"demo": true}` or `{"demo": "fail"}` to look at it without touching root or the reader.

## Face Unlock

Full-screen face setup, summoned by `reynard-security-face` and by Settings: a ferret on a darkened scrim that turns its head as the owner turns theirs, in a ring that fills, over a line that says what to do. `Setup.qml` asks Face Unlock's helper (`/usr/libexec/mask ask`, see `mask/src/wire.rs`) and keeps what it says: it takes the password, runs the camera, learns the face and tries it once. Closing the panel ends the process that asked, and with it the camera. `Head.js` wraps the paper pieces of Jill's head around a solid one. Summon it with `{"add": true, "name": "With glasses"}` for one more look, with `{"try": true}` to see whether it knows you, or with `{"demo": true}` to look at it without a camera or a password.

## Polkit agent

Theme-aware authentication dialog for privileged actions. It uses
Quickshell's native `Quickshell.Services.Polkit.PolkitAgent` backend and
runs inside the long-lived `reynard-shell` process, replacing the old
`polkit-gnome-authentication-agent-1` autostart.

## Dock

App dock shown on floating workspaces, and hidden on tiled ones and behind a fullscreen window. Floating is not a Hyprland layout, so the dock reads each workspace's mode through `reynard-hyprland-workspace-layout-current`, caches it, and is told to read again over `reynard-shell reynard.dock refresh` by the layout commands. `reynard-shell reynard.dock apps` toggles its grid of every app.

Its settings live in the `dock:` subtree of `shell.json`: `position` (`top`, `bottom`, `left` or `right`) and `pinned` (desktop ids). A `shell.json` without pins uses the defaults. `reynard dock` sets both.

## Reynard menu

Quickshell-powered Reynard command menu.
The menu UI lives in `menu/Menu.qml` as a first-party `menu` plugin and is
summoned through the shell (`reynard-shell shell summon reynard.menu ...`),
so it shares the long-running `reynard-shell` process instead of starting a
second Quickshell instance.

The menu definition lives outside the shell host code:

- defaults: `default/reynard/reynard-menu.jsonc`
- user extensions: `~/.config/reynard/extensions/reynard-menu.jsonc`

The shell parses both JSONC files at startup (with `watchChanges: true`
so edits take effect without a restart), evaluates `when:` / `checked:`
bash expressions in a single batched subprocess, and executes the
selected `action:` string directly via `Quickshell.execDetached`. The
long-running shell process keeps the parsed menu in memory, so the
keybind → IPC → visible path costs ~30ms cold.

## Coming soon

- `reynard.theme-switcher` — folds theme switching into the shell.
