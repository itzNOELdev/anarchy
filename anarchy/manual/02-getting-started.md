# Getting Started with Anarchy

Anarchy ships as atomic `x86_64` OCI images built on Fedora. You switch to an Anarchy image from Fedora Silverblue or Kinoite, or any other system that runs bootc, then reboot into the new deployment.

## Picking an image

Six desktop flavours exist, each with an optional `-nvidia` variant for dedicated NVIDIA GPUs:

| Image | Best for |
| --- | --- |
| `ghcr.io/itznoeldev/anarchy:latest` (`-nvidia`) | Standard desktop with Hyprland, Quickshell, Ghostty, Helium, Stash, and Neovim |
| `ghcr.io/itznoeldev/anarchy-gx:latest` (`-nvidia`) | Gaming setups (adds Steam, Wine, controller drivers and VR) |
| `ghcr.io/itznoeldev/anarchy-dx:latest` (`-nvidia`) | Development: Docker, podman, compilers and Cockpit |
| `ghcr.io/itznoeldev/anarchy-vx:latest` (`-nvidia`) | Development plus virtual machines (libvirt, QEMU, Incus) |
| `ghcr.io/itznoeldev/anarchy-ai:latest` (`-nvidia`) | AI work on local models (adds Ollama, llama.cpp and Whisper) |
| `ghcr.io/itznoeldev/anarchy-ax:latest` (`-nvidia`) | Everything: AI, development and virtualization stacks together |

Pick the standard image for Intel/AMD graphics or hybrid laptops that run the desktop on the integrated GPU, and the `-nvidia` build when driving displays directly with an NVIDIA card. Once installed, _Update > Flavour_ switches flavours and picks the NVIDIA build for you when the hardware calls for it.

## Switching to Anarchy

1. Install Fedora Silverblue or Kinoite, if the computer does not run a bootc system yet. Its installer is where you choose to encrypt the drive, and where you make your account.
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

## Encryption and automatic login

Whether the drive is encrypted is decided when the system is first installed. If yours is, you can have this computer [unlock it by itself](49-security.md#starting-up-without-typing-a-password), and sign you in as well.

## Region

Anarchy's desktop is in English. To write dates, numbers, and units in apps the way another region does, choose a locale in Settings, under _General > Region_ (`anarchy region formats <code>`; `anarchy region formats list` shows them all). To switch global vs China app options and mirrors, change _Anarchy edition_ on the same page (`anarchy region set cn` or `anarchy region set global`).

## Help if you're stuck

If you run into trouble, [open an issue](https://github.com/itzNOELdev/anarchy/issues) describing your hardware, image flavour, and what you tried.
