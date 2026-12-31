# System files

Copied onto the root of the image by `build_files/system-files.sh`, after the packages and the desktop: `shared/` onto every image, and `nvidia/`, `dx/`, `vx/`, `gx/` and `ai/` onto the flavours with that part. Files the desktop itself ships, the kernel, memory and network settings among them, are installed from `anarchy/` by `build_files/install-desktop.sh`; this tree holds only what belongs to the image, such as the login manager's config.
