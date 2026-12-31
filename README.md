# Reynard

Reynard is a keyboard-driven Linux desktop on Fedora, shipped as immutable x86_64 [bootc](https://github.com/bootc-dev/bootc) OCI images running Hyprland and Quickshell. It began as a fork of [Omarchy](https://github.com/omacom/omarchy) by DHH, whose design, shell, themes, and workflow tooling it carries forward.

## Choosing an image

Reynard ships in three editions, each built on Fedora's own bootc image, plus `-nvidia` variants carrying NVIDIA drivers and session configuration:

| Image | Best for |
| --- | --- |
| `reynard-sx` / `reynard-sx-nvidia` | Everyone: the whole desktop, with Hyprland, Quickshell, Ghostty, Helium, Stash and Neovim |
| `reynard-gx` / `reynard-gx-nvidia` | Gaming: adds Steam, Wine, MangoHud, Gamescope and VR |
| `reynard-dx` / `reynard-dx-nvidia` | Development: adds Docker, virtual machines (libvirt, QEMU, Incus) and local AI models (Ollama, llama.cpp, Whisper) |

- Pick the plain image for Intel/AMD graphics or hybrid laptops that keep the desktop on their integrated GPU.
- Pick the `-nvidia` image if you drive displays directly with an NVIDIA GPU (hybrid laptops still keep integrated-GPU guards in the `-nvidia` overlay).

## Installing and switching editions

From Fedora Silverblue or Kinoite, or any other system that runs bootc:

```bash
sudo bootc switch ghcr.io/reynard-linux/reynard-sx:latest
sudo systemctl reboot
```

Replace `reynard-sx` with `reynard-gx` or `reynard-dx` for another edition, and add `-nvidia` for an NVIDIA card. Switching editions on an already-installed system works the same way (`sudo bootc switch ghcr.io/reynard-linux/reynard-gx:latest`) and preserves your home directory and installed user software across the reboot. _Update > Edition_ does this for you and picks the `-nvidia` build when the hardware needs it.

## Image signing and cosign verification

CI signs every published image digest with Cosign (legacy registry signature tags) using [`cosign.pub`](cosign.pub), and the release workflow verifies that signature before promoting a build to `:latest` and dated tags.

Before switching to or pinning an image digest, you can verify it yourself:

```bash
cosign verify --key https://raw.githubusercontent.com/reynard-linux/reynard/main/cosign.pub ghcr.io/reynard-linux/reynard-sx:latest
```

**What this does and does not enforce:** Signing proves a build in `ghcr.io/reynard-linux/` came from CI and lets `cosign verify` check any tag or `@sha256:...` digest before you boot it. However, the default `/usr/share/containers/policy.json` inherited from Fedora uses `insecureAcceptAnything` for registries outside Red Hat, so `bootc switch` and `bootc upgrade` do not automatically reject an unsigned pull unless you verify a digest with `cosign verify` first or add a `sigstoreSigned` rule for `ghcr.io/reynard-linux` in `/etc/containers/policy.json`.

## Where user overrides go

The OS tree under `/usr/share/reynard/` is read-only and replaced atomically on every image upgrade. Default desktop configs are loaded from there directly, while your personal overrides live under `~/.config/` (for example `~/.config/hypr/hyprland.lua`, `~/.config/hypr/bindings.lua`, `~/.config/reynard/shell.json`, and `~/.XCompose`).

Use the CLI or Reynard Menu (`Setup -> Config`) to work with overrides:

```bash
reynard config edit hypr/bindings   # seeds ~/.config/hypr/bindings.lua if missing and opens your editor
reynard config reset hypr/bindings  # backs up your override so Hyprland uses the image default again
```

## Installing software

Because the base system image is immutable, extra applications and developer runtimes are installed into user/mutable spaces through supported managers (`Flatpak`, `Mise`, `Homebrew`, and upstream self-contained installers) rather than modifying `/usr`:

- Open the **Reynard Menu** (`Super + Space`) and browse **Install** or **Remove**.
- Or run `reynard software list`, `reynard software install <id>`, and `reynard software remove <id>` from a terminal.

## Updates and rollbacks

Run `reynard update` (or **Update -> Reynard** in the menu) to update everything cleanly:

- Stages the next bootc OS image (`bootc upgrade --quiet`) in the background without disturbing your running session.
- Updates user Flatpaks, Mise runtimes, and Homebrew packages, plus your active theme rendering if built-in defaults changed.

Reboot when ready to enter the new deployment. If an update ever causes trouble, return to the previous working OS image at any time:

```bash
sudo bootc rollback
sudo systemctl reboot
```

## The Reynard Manual

Press `Super + Space` and open _Learn > Reynard_ to read the manual on the desktop, or `reynard manual hotkeys` to go straight to a chapter. It lives in [`reynard/manual/`](reynard/manual/README.md), which is also where to read it here.

## Credits & License

Reynard is downstream of [Omarchy](https://github.com/omacom/omarchy) by DHH and contributors. Its system began as [Mink OS](https://github.com/reynard-linux/mink-os), also by Reynard Linux. Reynard is free software under the [GPL-3.0](LICENSE); the notices of the work it builds on are kept in [`NOTICE`](NOTICE).
