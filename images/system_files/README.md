# System files

Copied onto the root of the image by `build_files/system-files.sh`, after the packages and the desktop: `shared/` onto every image, `dx/` and `gx/` onto those editions, and `nvidia/` onto the `-nvidia` builds. Files the desktop itself ships, the kernel, memory and network settings among them, are installed from `reynard/` by `build_files/install-desktop.sh`; this tree holds only what belongs to the image, such as the login manager's config.
