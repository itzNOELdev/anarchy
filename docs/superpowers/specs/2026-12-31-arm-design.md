# Anarchy on ARM

Status: planned for after v1. Nothing is to be built before the maintainer says so.

The same Anarchy, with the same updates, on the ARM computers Fedora already supports well.

## Rules

- Follow Fedora and the Linux kernel for drivers, device trees and firmware. Anarchy has no kernel of its own.
- No fixes for a single laptop, unless the model is popular, someone can test it, and the fix is also sent upstream so that Anarchy's copy can go.
- The x86_64 images don't get bigger, slower or less tested because of ARM.
- ARM is marked experimental until it is proven on real laptops.

## Editions

| Order | Edition | When |
| --- | --- | --- |
| 1 | SX | First |
| 2 | DX | Once SX passes, without CUDA |
| 3 | GX | Once Steam on ARM works well on Fedora. Valve has an ARM client but doesn't support ordinary ARM Linux computers yet |
| 4 | The `-nvidia` builds | Only if there is demand |

An image keeps its name: `anarchy-sx` holds both architectures, and a computer picks its own.

## Where the parts come from

Looked up on 31 December 2026 for Fedora 45, against the 1,845 packages in SX.

| Part | Source | State |
| --- | --- | --- |
| The base image, and all but 141 packages | Fedora | Available for aarch64 |
| Snapdragon drivers, firmware, and a kernel that picks the device tree at boot | Fedora: its kernel, `qcom-firmware`, `kernel-uki-dtbloader` | Available |
| Video codecs | Negativo17 | Nearly all available |
| Docker, for DX | Docker's repository | Available |
| Anarchy's apps, Hyprland and its tools, fonts, small tools | `ferret-linux/packages` | To be built |
| Kernel modules | `ferret-linux/kernel-modules` | To be built |
| Helium and other programs taken ready-made | Their makers | To be checked; left out where there is no ARM version |

## Package lists

Each package is in exactly one of three lists:

- **common**: nearly everything. The current files, such as `system.sh` and `packages.sh`, stay this list.
- **amd64**: drivers for Intel's and AMD's processors and graphics that ARM has no use for, `microcode_ctl`, `zenergy`, and the boot files of a PC.
- **arm64**: `qcom-firmware`, Qualcomm's helpers (`qrtr`, `rmtfs`, `tqftpserv`), and ARM's boot files.

## Kernel modules

- The same ones as on x86_64, without `zenergy` and `wl`. One that doesn't build on ARM is left out.
- None are added for ARM: Fedora's kernel has the Snapdragon drivers, and Omarchy's ARM lists add only NVIDIA's.
- None are added for Intel's IPU6 and IPU7 cameras on x86_64 either. Fedora's kernel reads those cameras and libcamera processes the picture. RPM Fusion packages Intel's own stack for IPU6, which is the first thing to try if cameras are reported broken; nobody packages it for IPU7.

## Steps

Each is finished and tested before the next.

1. Check what is still open: the ready-made programs, and a test build of every kernel module.
2. Split the package lists. The x86_64 images must come out identical, which two builds and `images/rechunk` show.
3. Build the apps and modules for ARM.
4. Build SX on GitHub's ARM machines and pass every image check.
5. Run it in a virtual machine: install, log in, update, undo an update. This is the first experimental release, which Macs can also run in a virtual machine.
6. DX, tested the same way.
7. One or two Snapdragon laptops: screen, sound, Wi-Fi, sleep, battery, camera, disk unlock.
8. Publish which models work, and how well.
9. GX.
10. Running directly on M-series Macs, as a plan of its own once Linux on M1 to M3 is stable and there is a Mac to test on.

## Not included

Raspberry Pi and other small boards, and phones.

## Unknown until tried

- How well Hyprland runs on Snapdragon graphics, and whether Rouse's splash and disk unlock work there. Both need a real laptop: without one, the work stops after step 6.
- Which kernel modules build on ARM.

## To decide later

- Which laptops, and who has one to test.
- Whether to include FEX, which runs x86 programs, outside GX.
- How people install it, as Anarchy has no installer image of its own.
