# Anarchy

Anarchy is a keyboard-driven Linux desktop built on [Mink OS](https://github.com/ferret-linux) and shipped as immutable x86_64 [bootc](https://github.com/bootc-dev/bootc) OCI images running Hyprland and Quickshell. It began as a fork of [Omarchy](https://github.com/omacom/omarchy) by DHH, whose design, shell, themes, and workflow tooling it carries forward.

## Choosing an image

Anarchy ships four desktop flavours, each built directly on the matching Mink OS base image, plus `-nvidia` variants carrying NVIDIA drivers and session configuration:

| Image | Base | Best for |
| --- | --- | --- |
| `anarchy` / `anarchy-nvidia` | `mink-os` / `mink-os-nvidia` | Daily desktop use with Hyprland, Quickshell, Ghostty, Helium, Stash, and Neovim |
| `anarchy-gx` / `anarchy-gx-nvidia` | `mink-os-gx` / `mink-os-gx-nvidia` | Gaming setups (adds Steam and Mink gaming packages) |
| `anarchy-dx` / `anarchy-dx-nvidia` | `mink-os-dx` / `mink-os-dx-nvidia` | Development workstations using Mink's `-dx` toolset |
| `anarchy-vx` / `anarchy-vx-nvidia` | `mink-os-vx` / `mink-os-vx-nvidia` | Development plus local virtualization (`-vx`) |

- Pick the plain image for Intel/AMD graphics or hybrid laptops that keep the desktop on their integrated GPU.
- Pick the `-nvidia` image if you drive displays directly with an NVIDIA GPU (hybrid laptops still keep integrated-GPU guards in the `-nvidia` overlay).

## Installing and switching flavours

From an existing Mink OS or compatible bootc system:

```bash
sudo bootc switch ghcr.io/itznoeldev/anarchy:latest
sudo systemctl reboot
```

Replace `anarchy` with any of the six flavours (`anarchy-gx`, `anarchy-dx`, `anarchy-vx`, `anarchy-ai`, `anarchy-ax`, or their `-nvidia` counterparts). Switching flavours on an already-installed system works the same way (`sudo bootc switch ghcr.io/itznoeldev/anarchy-gx:latest`) and preserves your home directory and installed user software across the reboot. _Update > Image_ does this for you and picks the `-nvidia` build when the hardware needs it.

## Image signing and cosign verification

CI signs every published image digest with Cosign (legacy registry signature tags) using [`cosign.pub`](cosign.pub), and the release workflow verifies that signature before promoting a build to `:latest` and dated tags.

Before switching to or pinning an image digest, you can verify it yourself:

```bash
cosign verify --key https://raw.githubusercontent.com/itzNOELdev/anarchy/main/cosign.pub ghcr.io/itznoeldev/anarchy:latest
```

**What this does and does not enforce:** Signing proves a build in `ghcr.io/itznoeldev/` came from CI and lets `cosign verify` check any tag or `@sha256:...` digest before you boot it. However, the default `/usr/share/containers/policy.json` inherited from Fedora/Mink uses `insecureAcceptAnything` for registries outside Red Hat, so `bootc switch` and `bootc upgrade` do not automatically reject an unsigned pull unless you verify a digest with `cosign verify` first or add a `sigstoreSigned` rule for `ghcr.io/itznoeldev` in `/etc/containers/policy.json`.

## Where user overrides go

The OS tree under `/usr/share/anarchy/` is read-only and replaced atomically on every image upgrade. Default desktop configs are loaded from there directly, while your personal overrides live under `~/.config/` (for example `~/.config/hypr/hyprland.lua`, `~/.config/hypr/bindings.lua`, `~/.config/anarchy/shell.json`, and `~/.XCompose`).

Use the CLI or Anarchy Menu (`Setup -> Config`) to work with overrides:

```bash
anarchy config edit hypr/bindings   # seeds ~/.config/hypr/bindings.lua if missing and opens your editor
anarchy config reset hypr/bindings  # backs up your override so Hyprland uses the image default again
```

## Installing software

Because the base system image is immutable, extra applications and developer runtimes are installed into user/mutable spaces through supported managers (`Flatpak`, `Mise`, `Homebrew`, and upstream self-contained installers) rather than modifying `/usr`:

- Open the **Anarchy Menu** (`Super + Alt + Space`) and browse **Install** or **Remove**.
- Or run `anarchy software list`, `anarchy software install <id>`, and `anarchy software remove <id>` from a terminal.

## Updates and rollbacks

Run `anarchy update` (or **Update -> Anarchy** in the menu) to update everything cleanly:

- Stages the next bootc OS image (`bootc upgrade --quiet`) in the background without disturbing your running session.
- Updates user Flatpaks, Mise runtimes, Homebrew packages, and firmware (`fwupdmgr`), plus your active theme rendering if built-in defaults changed.

Reboot when ready to enter the new deployment. If an update ever causes trouble, return to the previous working OS image at any time:

```bash
sudo bootc rollback
sudo systemctl reboot
```

## The Anarchy Manual

The manual lives in [`anarchy/manual/`](anarchy/manual/), which is its authoritative source.

- [Welcome to Anarchy!](anarchy/manual/01-welcome-to-anarchy.md)

**Installing**

- [Getting Started with Anarchy](anarchy/manual/02-getting-started.md)
- [Supported Hardware & Virtual Machines](anarchy/manual/03-anarchy-on.md)

**The Desktop**

- [Coming From Mac or Windows](anarchy/manual/07-coming-from-mac-or-windows.md)
- [Windows & Workspaces](anarchy/manual/08-navigation.md)
- [The Top Bar](anarchy/manual/09-the-top-bar.md)
- [Hotkeys](anarchy/manual/10-hotkeys.md)
- [Clipboard](anarchy/manual/11-unified-clipboard-history.md)
- [Notifications & Notices](anarchy/manual/12-notices.md)
- [Reminders](anarchy/manual/13-reminders.md)
- [Screenshots & Recording](anarchy/manual/14-screenshots-recording.md)
- [Text Extraction & Dictation](anarchy/manual/15-text-extraction-dictation.md)
- [Toggles, Idle & the Screensaver](anarchy/manual/16-toggles-idle-screensaver.md)

**Apps**

- [Installing and Removing Software](anarchy/manual/17-other-packages.md)
- [Browsers](anarchy/manual/18-browsers.md)
- [Web Apps](anarchy/manual/19-web-apps.md)
- [Desktop Apps](anarchy/manual/20-guis.md)
- [Commercial Apps & Services](anarchy/manual/22-commercial-apps-services.md)
- [Gaming](anarchy/manual/23-gaming.md)

**Terminal & Development**

- [Terminal](anarchy/manual/25-terminal.md)
- [Prompt](anarchy/manual/26-prompt.md)
- [Shell Tools](anarchy/manual/27-shell-tools.md)
- [Shell Functions](anarchy/manual/28-shell-functions.md)
- [Terminal Apps](anarchy/manual/29-tuis.md)
- [Neovim](anarchy/manual/30-neovim.md)
- [Development Tools](anarchy/manual/31-development-tools.md)
- [AI Agents](anarchy/manual/32-ai.md)
- [The anarchy Command](anarchy/manual/33-anarchy-cli.md)

**Hardware**

- [Monitors](anarchy/manual/34-monitors.md)
- [Keyboard, Mouse, Trackpad](anarchy/manual/35-keyboard-mouse-trackpad.md)
- [Networking](anarchy/manual/36-networking.md)
- [Power & Sleep](anarchy/manual/37-system-sleep.md)
- [Hardware Authentication](anarchy/manual/38-hardware-authentication.md)

**Making It Yours**

- [Themes](anarchy/manual/39-themes.md)
- [Backgrounds](anarchy/manual/40-backgrounds.md)
- [Fonts](anarchy/manual/41-fonts.md)
- [Branding](anarchy/manual/42-branding.md)
- [Making Your Own Theme](anarchy/manual/43-making-your-own-theme.md)
- [Configuration Files (Dotfiles)](anarchy/manual/44-dotfiles.md)
- [Common Tweaks](anarchy/manual/45-common-tweaks.md)
- [Shell Plugins](anarchy/manual/46-shell-plugins.md)

**Keeping It Safe**

- [Updates](anarchy/manual/47-updates.md)
- [Security](anarchy/manual/49-security.md)

**Help**

- [Troubleshooting](anarchy/manual/50-troubleshooting.md)
- [FAQ](anarchy/manual/51-faq.md)

## Credits & License

Anarchy is downstream of [Omarchy](https://github.com/omacom/omarchy) by DHH and contributors, built on [Mink OS](https://github.com/ferret-linux). Anarchy is released under the [MIT License](https://opensource.org/licenses/MIT); the original copyright notice is kept in [`LICENSE`](LICENSE).
