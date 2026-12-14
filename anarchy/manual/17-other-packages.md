# Installing and Removing Software

Because Anarchy runs on an immutable Fedora bootc image, extra apps and developer tools are installed into user or mutable locations rather than modifying `/usr`. Anarchy's unified router `anarchy software` handles them through supported managers: Flatpak, Mise, Homebrew, and self-contained upstream installers.

| You want to | Menu | Terminal |
| --- | --- | --- |
| Browse and install apps | _Install_ | `anarchy software install <id>` |
| Inspect the software catalog | | `anarchy software list` |
| Remove installed software | _Remove_ | `anarchy software remove <id>` |

The _Install_ menu provides curated installers set up for Anarchy: see [browsers](18-browsers.md), [development tools](31-development-tools.md), [AI](32-ai.md), [commercial apps and services](22-commercial-apps-services.md), [web apps](19-web-apps.md), and [gaming](23-gaming.md).

Entries labelled `(WIP)` in the menu do not yet have an upstream Flatpak, Mise, Homebrew, or self-updating route on bootc images.

## Flatpak

Graphical desktop applications (such as browsers, Signal, Slack, LocalSend, RetroArch, and Steam launchers) are installed via [Flatpak](https://flatpak.org/) in user scope (`--user`) from Flathub. Flatpak apps appear automatically in the Anarchy menu and apps grid (`Super + Alt + Space`) and are updated when you run `anarchy update`.

## Homebrew & Mise

Command-line packages outside the base image are best installed through [Homebrew](https://brew.sh/) (`brew install <formula>`), while language runtimes and version-pinned developer CLIs belong in [Mise](https://mise.jdx.dev/) (`mise use -g <tool>`). Both are kept up to date automatically by `anarchy update`.

## AppImages

An AppImage is a single self-contained executable app bundle. You can launch one directly (`chmod +x ~/Downloads/App.AppImage`), or add and manage AppImages through Anarchy Settings (`den`), which tracks them in `~/Applications/` and creates launcher entries for them.

## Uninstalling an app

The quickest way to remove an optional app or web app is from _Remove_ in the Anarchy menu (`Super + Space`), via `anarchy software remove <id>`, or by deleting a custom web app from the apps grid (`Super + Alt + Space`). Image-owned default apps cannot be removed with `anarchy software remove`.
