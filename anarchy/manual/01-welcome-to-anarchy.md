# Welcome to Anarchy!

Anarchy is a Fedora-based [bootc](https://github.com/bootc-dev/bootc) desktop image built on [Mink OS](https://github.com/ferret-linux), running the tiling window manager [Hyprland](https://hypr.land/) (windows arrange themselves side by side instead of overlapping) and the desktop shell [Quickshell](https://quickshell.org/). Derived from [Omarchy](https://github.com/omacom/omarchy) by DHH, it comes ready to use with Ghostty (alongside Foot and Kitty), Helium, the Stash file manager, and Neovim.

This isn't a grab bag of loose packages. It's a coherent image-based desktop built around aesthetics, keyboard-driven navigation, and atomic OS updates, where the base system under `/usr/share/anarchy/` is immutable and your personal configuration stays cleanly under `~/.config/`.

Developing an eye for a system heavy on TUIs, keyboard shortcuts, and tiling windows can be an acquired taste. Embrace the workflow: plain configuration files under `~/.config/`, terminal tooling in your path, and instant rollback at the OS level if an upgrade ever gets in the way.

This manual is on your computer too, and works offline: open _Learn > Anarchy_ in the Anarchy menu (`Super + Space`), or run `anarchy manual hotkeys` to go straight to a chapter. Press `/` there to search all of it and `?` for the other keys.

Let's get started with the basics.
