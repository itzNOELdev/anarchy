# Anarchy

Anarchy is a keyboard-driven Linux desktop built on [Mink OS](https://github.com/ferret-linux) and shipped as immutable x86_64 [bootc](https://github.com/bootc-dev/bootc) OCI images running Hyprland and Quickshell. It began as a fork of [Omarchy](https://github.com/omacom/omarchy) by DHH, whose design, shell, themes, and workflow tooling it carries forward.

## Choosing an image

Anarchy ships six desktop flavours, each built directly on the matching Mink OS base image, plus `-nvidia` variants carrying NVIDIA drivers and session configuration:

| Image | Base | Best for |
| --- | --- | --- |
| `anarchy` / `anarchy-nvidia` | `mink-os` / `mink-os-nvidia` | Daily desktop use with Hyprland, Quickshell, Ghostty, Helium, Stash, and Neovim |
| `anarchy-gx` / `anarchy-gx-nvidia` | `mink-os-gx` / `mink-os-gx-nvidia` | Gaming setups (adds Steam and Mink gaming packages) |
| `anarchy-dx` / `anarchy-dx-nvidia` | `mink-os-dx` / `mink-os-dx-nvidia` | Development workstations using Mink's `-dx` toolset |
| `anarchy-vx` / `anarchy-vx-nvidia` | `mink-os-vx` / `mink-os-vx-nvidia` | Development plus local virtualization (`-vx`) |
| `anarchy-ai` / `anarchy-ai-nvidia` | `mink-os-ai` / `mink-os-ai-nvidia` | AI work on local models (adds Ollama) |
| `anarchy-ax` / `anarchy-ax-nvidia` | `mink-os-ax` / `mink-os-ax-nvidia` | Everything: AI, development and virtualization together |

- Pick the plain image for Intel/AMD graphics or hybrid laptops that keep the desktop on their integrated GPU.
- Pick the `-nvidia` image if you drive displays directly with an NVIDIA GPU (hybrid laptops still keep integrated-GPU guards in the `-nvidia` overlay).

## Installing and switching flavours

From an existing Mink OS or compatible bootc system:

```bash
sudo bootc switch ghcr.io/itznoeldev/anarchy:latest
sudo systemctl reboot
```

Replace `anarchy` with any of the six flavours (`anarchy-gx`, `anarchy-dx`, `anarchy-vx`, `anarchy-ai`, `anarchy-ax`, or their `-nvidia` counterparts). Switching flavours on an already-installed system works the same way (`sudo bootc switch ghcr.io/itznoeldev/anarchy-gx:latest`) and preserves your home directory and installed user software across the reboot. _Update > Flavour_ does this for you and picks the `-nvidia` build when the hardware needs it.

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

- Open the **Anarchy Menu** (`Super + Space`) and browse **Install** or **Remove**.
- Or run `anarchy software list`, `anarchy software install <id>`, and `anarchy software remove <id>` from a terminal.

## Updates and rollbacks

Run `anarchy update` (or **Update -> Anarchy** in the menu) to update everything cleanly:

- Stages the next bootc OS image (`bootc upgrade --quiet`) in the background without disturbing your running session.
- Updates user Flatpaks, Mise runtimes, and Homebrew packages, plus your active theme rendering if built-in defaults changed.

Reboot when ready to enter the new deployment. If an update ever causes trouble, return to the previous working OS image at any time:

```bash
sudo bootc rollback
sudo systemctl reboot
```

## The Anarchy Manual

Press `Super + Space` and open _Learn > Anarchy_ to read the manual on the desktop, or `anarchy manual hotkeys` to go straight to a chapter. It lives in [`anarchy/manual/`](anarchy/manual/README.md), which is also where to read it here.

## Credits & License

Anarchy is downstream of [Omarchy](https://github.com/omacom/omarchy) by DHH and contributors, built on [Mink OS](https://github.com/ferret-linux). Anarchy is released under the [MIT License](https://opensource.org/licenses/MIT); the original copyright notice is kept in [`LICENSE`](LICENSE).
