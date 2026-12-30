# rouse

Native DRM/KMS boot splash and LUKS unlock prompt daemon for Anarchy.

Renders the themed boot screen, centered five-band Anarchy wordmark, and password unlock prompt directly into dumb DRM framebuffers with FreeType2, `libinput`, and `libxkbcommon`—without needing Sway, Wayland, Qt, Mesa, or seatd in the initramfs.

Supports multi-GPU outputs, HiDPI scaling, keyboard layout switching, password reveal toggle, relative and absolute pointer/touch input, live DRM hot-swap when a native GPU replaces `simpledrm`, and flicker-free `DRM_IOCTL_MODE_CLOSEFB` graphical handoff into Hyprland.

From the password's submission until the desktop takes over, the wordmark's five bars roll down over it. They also roll when nothing asks for a password within half a second, as with a drive the TPM unlocks or one that isn't encrypted, and rest while a prompt is up. They settle before the handoff, so the last frame is the wordmark at rest, as the desktop's startup cover draws it. `--render-preview --phase progress --roll <ms>` renders a frame of it.

Build with `make` (needs `libdrm`, `freetype2`, `libinput`, `libxkbcommon`, `libudev`, `pkgconf`, and a C compiler) and install with `make install` (installs to `/usr/lib/anarchy-splash/rouse`).

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
