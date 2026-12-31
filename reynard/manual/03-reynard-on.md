# Supported Hardware & Virtual Machines

Reynard targets `x86_64` PCs, laptops, and workstations supported by Fedora. Non-x86 architectures (ARM, Snapdragon laptops, Apple Silicon bare metal, and Raspberry Pi) are not supported.

## NVIDIA systems

Use the `-nvidia` variants (the name of any [image](02-getting-started.md#picking-an-image) with `-nvidia` at the end, such as `reynard-gx-nvidia`) on systems with NVIDIA GPUs. They carry NVIDIA's own driver, the Hyprland settings it needs, and what keeps the desktop on the integrated GPU of a hybrid laptop.

## Virtual machines

You can test Reynard inside QEMU/KVM or another hypervisor capable of booting Fedora bootc images:

- Install Fedora Silverblue in a VM (`x86_64`), enable 3D acceleration / virtio-gpu if available, and run `sudo bootc switch ghcr.io/reynard-linux/reynard-sx:latest` followed by a reboot.
- Reynard's own automated bootc VM tests under `reynard/test/bootc-vm` boot converted raw images directly in QEMU with TPM and LUKS support.

## Something else!

If you're trying to get Reynard working on hardware or a VM setup with issues specific to the desktop, [open an issue](https://github.com/reynard-linux/reynard/issues) describing your setup and GPU/hardware model.
