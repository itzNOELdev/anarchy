# Installing and Removing Software

Because Reynard runs on an immutable Fedora bootc image, extra apps and developer tools are installed into user or mutable locations rather than modifying `/usr`. Reynard's unified router `reynard software` handles them through supported managers: Flatpak, Mise, Homebrew, and self-contained upstream installers.

| You want to | Menu | Terminal |
| --- | --- | --- |
| Browse and install apps | _Install_ | `reynard software install <id>...` |
| Inspect the software catalog | | `reynard software list` |
| Remove installed software | _Remove_ | `reynard software remove <id>...` |

The _Install_ menu provides curated installers set up for Reynard: see [browsers](18-browsers.md), [development tools](31-development-tools.md), [AI](32-ai.md), [commercial apps and services](22-commercial-apps-services.md), [web apps](19-web-apps.md), and [gaming](23-gaming.md).


## Flatpak

Graphical desktop applications (such as browsers, Signal, Slack, LocalSend, RetroArch, and Steam launchers) are installed via [Flatpak](https://flatpak.org/) from Flathub, for [everyone on the computer](48-sharing-a-computer.md#what-is-shared) when an administrator installs them and for one person otherwise, and a few more, marked experimental, from [FlatPark](https://flatpark.org/): some [AI apps](32-ai.md#desktop-apps), two [editors](31-development-tools.md#alternative-editors), and [DaVinci Resolve](#davinci-resolve). Flatpak apps appear automatically in the Reynard menu and app launcher (`Super + Alt + Space`) and are updated when you run `reynard update`.

Installs from the menu run in the background, one at a time, with a notification that follows the download. Click it at the end to open a Flatpak app. If one fails, it says why, and offers to try again, show the log, or run it in a terminal. The few that ask a question or need your password open a terminal instead.

To watch one in a terminal instead, hold `Ctrl` as you pick it in the menu: a terminal icon shows at the right of the row.

Installs and removals wait for one another, so you can start several at once. Removals run the same way. Removing an app keeps its data, and the notification says how much there is, with a button to delete it. Leave it and the data stays, ready for when you install the app again. Runtimes that no app uses any more are cleaned up too. Tailscale and Sunshine ask for your password in a popup before they are removed.

## Homebrew & Mise

Command-line packages outside the base image are best installed through [Homebrew](https://brew.sh/) (`brew install <formula>`), while language runtimes and version-pinned developer CLIs belong in [Mise](https://mise.jdx.dev/) (`mise use -g <tool>`). Both are kept up to date by `reynard update`.

Homebrew is ready from the first start, and there is one copy of it for everyone on the computer:

- Administrators install, update and remove with it. Anyone else is asked for an administrator's password.
- Everyone can run what is installed. Where the system has a program of the same name, the system's is the one that runs. `$(brew --prefix)/bin/git` runs Homebrew's `git` all the same.
- It belongs to an account of its own, `linuxbrew`, so nothing it installs can read your files while it is being installed. Don't use `sudo` with it.
- What it runs with `brew services` belongs to that account too, and keeps running when you log out.
- What is installed with it is updated in the background once a day. `sudo systemctl disable --now homebrew-update.timer` stops that.
- If it ever breaks, `brew-repair` puts it back in order and keeps what you installed.

## AppImages

An AppImage is a single self-contained executable app bundle. You can launch one directly (`chmod +x ~/Downloads/App.AppImage`), or add and manage AppImages through Reynard Settings (`den`), which tracks them in `~/Applications/` and creates launcher entries for them.

## Uninstalling an app

The quickest way to remove an optional app or web app is from _Remove_ in the Reynard menu (`Super + Space`), via `reynard software remove <id>`, or by deleting a custom web app from the app launcher (`Super + Alt + Space`). Image-owned default apps cannot be removed with `reynard software remove`.

## DaVinci Resolve

_Install > Media_ has DaVinci Resolve and the paid DaVinci Resolve Studio. Either one installs a small installer, not made or supported by Blackmagic. Open it and choose _Install Now_, and it downloads Resolve itself from Blackmagic, which is several gigabytes. Studio needs your own licence.

If Resolve complains about its GPU processing mode on an AMD graphics card, see the installer's [AMD guide](https://github.com/night199uk/resolve-flatpak/blob/main/docs/amd-gpu.md). Resolve is kept with its data, so after removing it, choose _Delete data_ in the notification to get the space back.
