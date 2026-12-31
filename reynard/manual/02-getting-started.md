# Getting Started with Reynard

Reynard ships as atomic `x86_64` OCI images built on Fedora. You switch to a Reynard image from Fedora Silverblue or Kinoite, or any other system that runs bootc, then reboot into the new deployment.

## Picking an image

Reynard comes in three editions, each with an optional `-nvidia` variant for dedicated NVIDIA GPUs:

| Image | Best for |
| --- | --- |
| `ghcr.io/reynard-linux/reynard-sx:latest` (`-nvidia`) | Everyone: the whole desktop, with Hyprland, Quickshell, Ghostty, Helium, Stash and Neovim |
| `ghcr.io/reynard-linux/reynard-gx:latest` (`-nvidia`) | Gaming: adds Steam, Wine, MangoHud, Gamescope and VR |
| `ghcr.io/reynard-linux/reynard-dx:latest` (`-nvidia`) | Development: adds Docker, virtual machines (libvirt, QEMU, Incus) and local AI models (Ollama, llama.cpp, Whisper) |

Pick the standard image for Intel/AMD graphics or hybrid laptops that run the desktop on the integrated GPU, and the `-nvidia` build when driving displays directly with an NVIDIA card. Once installed, _Update > Edition_ switches editions and picks the NVIDIA build for you when the hardware calls for it.

## Switching to Reynard

1. Install Fedora Silverblue or Kinoite, if the computer does not run a bootc system yet. Its installer is where you choose to encrypt the drive, and where you make your account.
2. Verify the signed image tag or digest if you want to check provenance against [`cosign.pub`](../../cosign.pub):

```bash
cosign verify --key https://raw.githubusercontent.com/reynard-linux/reynard/main/cosign.pub ghcr.io/reynard-linux/reynard-sx:latest
```

3. Switch deployments and reboot:

```bash
sudo bootc switch ghcr.io/reynard-linux/reynard-sx:latest
sudo systemctl reboot
```

Switching between editions later works the same way (`sudo bootc switch ghcr.io/reynard-linux/reynard-gx:latest`) without touching your home directory.

## Use a wired or 2.4 GHz keyboard for disk unlock

If your drive uses full-disk LUKS encryption, unlock happens before Bluetooth initializes. You will need a built-in keyboard, a wired keyboard, or a 2.4 GHz wireless dongle at the LUKS unlock prompt.

## Encryption and automatic login

Whether the drive is encrypted is decided when the system is first installed. If yours is, you can have this computer [unlock it by itself](49-security.md#starting-up-without-typing-a-password), and sign you in as well.

## Region

Reynard's desktop is in English. To write dates, numbers, and units in apps the way another region does, choose a locale in Settings, under _General > Region_ (`reynard region formats <code>`; `reynard region formats list` shows them all). To switch global vs China app options and mirrors, change _Reynard edition_ on the same page (`reynard region set cn` or `reynard region set global`).

## Help if you're stuck

If you run into trouble, [open an issue](https://github.com/reynard-linux/reynard/issues) describing your hardware, edition, and what you tried.
