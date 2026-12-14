# Getting Started with Anarchy

Anarchy ships as atomic `x86_64` OCI images built on Mink OS, rather than a traditional Arch ISO installer. You switch to an Anarchy image from an existing Mink OS or Fedora bootc installation, then reboot into the new deployment.

## Picking an image

Four desktop flavours exist, each with an optional `-nvidia` variant for dedicated NVIDIA GPUs:

| Image | Best for |
| --- | --- |
| `ghcr.io/itznoeldev/anarchy:latest` (`-nvidia`) | Standard desktop with Hyprland, Quickshell, Ghostty, Helium, Stash, and Neovim |
| `ghcr.io/itznoeldev/anarchy-gx:latest` (`-nvidia`) | Gaming setups (adds Steam and Mink gaming tools) |
| `ghcr.io/itznoeldev/anarchy-dx:latest` (`-nvidia`) | Development workstations with Mink's `-dx` package set |
| `ghcr.io/itznoeldev/anarchy-vx:latest` (`-nvidia`) | Development plus local virtualization (`-vx`) |

Pick the standard image for Intel/AMD graphics or hybrid laptops that run the desktop on the integrated GPU, and the `-nvidia` build when driving displays directly with an NVIDIA card.

## Switching to Anarchy

1. Ensure your machine is running Mink OS or a compatible Fedora bootc deployment (LUKS disk encryption and user creation belong to the initial Mink OS installation).
2. Verify the signed image tag or digest if you want to check provenance against [`cosign.pub`](../../cosign.pub):

```bash
cosign verify --key https://raw.githubusercontent.com/itzNOELdev/anarchy/main/cosign.pub ghcr.io/itznoeldev/anarchy:latest
```

3. Switch deployments and reboot:

```bash
sudo bootc switch ghcr.io/itznoeldev/anarchy:latest
sudo systemctl reboot
```

Switching between flavours later works the same way (`sudo bootc switch ghcr.io/itznoeldev/anarchy-gx:latest`) without touching your home directory.

## Use a wired or 2.4 GHz keyboard for disk unlock

If your drive uses full-disk LUKS encryption, unlock happens before Bluetooth initializes. You will need a built-in keyboard, a wired keyboard, or a 2.4 GHz wireless dongle at the LUKS unlock prompt.

## Encryption and passwordless login

Anarchy relies on Mink OS's encrypted LUKS root layout configured when the machine is provisioned. For a headless or dedicated agent workstation that must boot straight to a desktop without typing a disk password or login prompt, see [Passwordless login](49-security.md#passwordless-login).

## Language and region

Anarchy translates its shell, menus, keybinding cheatsheet, and CLI prompts across 50 languages, with English as the default.

To switch languages, open the Anarchy menu (`Super + Space`) and go to _Setup > Region > Language_, or run `anarchy language <code>` (`anarchy language list` shows all codes). The shell, menu, and Anarchy notifications update immediately, and newly launched apps follow suit.

To keep English while changing dates, numbers, and clock formats for another region, choose a locale under _Setup > Region > Formats_ (`anarchy region formats <code>`). To switch global vs China app options and mirrors, open _Setup > Region > Edition_ (`anarchy region set cn` or `anarchy region set global`).

## Help if you're stuck

If you run into trouble, [open an issue](https://github.com/itzNOELdev/anarchy/issues) describing your hardware, image flavour, and what you tried.
