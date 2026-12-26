# Supported Hardware & Virtual Machines

Anarchy targets `x86_64` PCs, laptops, and workstations supported by Fedora and Mink OS. Non-x86 architectures (ARM, Snapdragon laptops, Apple Silicon bare metal, and Raspberry Pi) are not supported.

## NVIDIA systems

Use the `-nvidia` flavour variants (the name of any [image](02-getting-started.md#picking-an-image) with `-nvidia` at the end, such as `anarchy-gx-nvidia`) on systems with NVIDIA GPUs. Kernel drivers and hardware quirks come from the matching Mink OS `-nvidia` base, while Anarchy's NVIDIA overlay supplies the Hyprland session settings and hybrid laptop iGPU guards.

## Virtual machines

You can test Anarchy inside QEMU/KVM or another hypervisor capable of booting Mink OS or Fedora bootc images:

- Provision or boot a Mink OS VM (`x86_64`), enable 3D acceleration / virtio-gpu if available, and run `sudo bootc switch ghcr.io/itznoeldev/anarchy:latest` followed by a reboot.
- Anarchy's own automated bootc VM tests under `anarchy/test/bootc-vm` boot converted raw images directly in QEMU with TPM and LUKS support.

## Something else!

If you're trying to get Anarchy working on hardware or a VM setup with issues specific to the desktop, [open an issue](https://github.com/itzNOELdev/anarchy/issues) describing your setup and GPU/hardware model.
