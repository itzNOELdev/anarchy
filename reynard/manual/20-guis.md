# Desktop Apps

These are the graphical apps included with or integrated into Reynard. Most open from the Reynard menu (`Super + Space`) or via dedicated hotkeys. Browsers have [their own chapter](18-browsers.md), as do [web apps](19-web-apps.md) and [terminal apps](29-tuis.md).

## Files and disks

### Stash (Files)

Stash is the graphical file manager. `Super + Shift + F` opens it, and `Super + Shift + Alt + F` opens it in the directory your active terminal is sitting in. `Ctrl + L` lets you jump to a path directly, and hitting `Space` previews images, videos, archives, fonts, and PDFs without opening another app.

Tabs (`Ctrl + T`, `Ctrl + W`, `Ctrl + Shift + T`), split panes (`Ctrl + Alt + N`), and the Shelf drawer keep multi-folder moves tidy. Use `Ctrl + Shift + P` for the Command Palette (including Properties, Storage & Devices, Git Status & Diff, Terminal Drawer, Plugins & Integrations, and Find Duplicates), `Ctrl + Shift + O` for the Operations Center, `Ctrl + Shift + F` for distraction-free browsing, and `Ctrl + ,` for Preferences and keymap profiles.

![Files showing the Pictures folder in columns with a preview and details of the selected image](images/guis-stash.webp)

Plug in a USB stick or an SD card and `udisks2` mounts it automatically in the sidebar. Double-clicking opens common file types in your defaults: text and code in your default editor, images in imv, video and audio in mpv, PDFs in Papers, and web links in Helium (or your chosen default browser).

An encrypted drive asks for its password when plugged in. To have one unlock automatically:

1. Add a keyfile to it with `sudo cryptsetup luksAddKey /dev/sdX1 <keyfile>`.
2. Find the UUID of the encrypted partition with `lsblk -dno UUID /dev/sdX1`.
3. Put the keyfile at `~/.config/reynard/drive-keys/<UUID>`, readable only by you (`chmod 600`).

#### Other computers, network shares, and phones

Machines on your [Tailscale](36-networking.md#tailscale) network show up in the sidebar and open over SFTP.

A Windows share (`smb://`) or NAS (`nfs://`) can be mounted with `gio`:

```bash
gio mount smb://nas.local/photos
```

The share mounts under `/run/user/$UID/gvfs/` and can be pinned in Stash. Disconnect with `gio mount -u smb://nas.local/photos`. An Android phone connected in _File transfer_ mode appears under `mtp://` (`gio mount -li` shows its URI).

#### Opening a file in a different app

Right-click a file in Stash (or press `Alt + Enter`) to open it with another application, or change system defaults with `xdg-mime default <desktop-id> <mime-type>`. Your default browser, terminal, and editor are picked under _Setup > Defaults_.

#### Yazi instead of Stash

If you'd rather have your file manager in the terminal, pick [Yazi](https://yazi-rs.github.io/) under _Setup > Default Apps_ (`reynard default file-manager yazi`). `Super + Shift + F` follows your choice, and _Remove > File Manager_ brings Stash back.

### Viewers

imv shows images (`n` and `p` step through the folder, `+` and `-` zoom), mpv plays video and audio (`Space` pauses, arrows seek, `q` quits), and Papers reads PDFs. All three come installed and open from Stash or `xdg-open`; pick other apps with `xdg-mime default`.

### Disktree

When disk usage grows, run `disktree` (or launch _Disktree_ from the Reynard menu) to browse a treemap of your files. Run `disktree --disk` to inspect the whole filesystem.

## Settings

Reynard Settings (`den`, available as _Settings_ in the menu) gives you a clean graphical panel for displays, Wi-Fi/VPN, bar/dock layout, themes, keyboard layouts, security toggles, sync/backup, installed software, and AppImages.

## Screenshots and annotation

`Print Screen` (or `Super + Ctrl + Alt + C`) opens Snare to pick a region, window or screen and annotate it. Reynard also has OCR text extraction (`Super + Ctrl + Print Screen`), and a color picker (`Super + Print Screen`). See [screenshots & recording](14-screenshots-recording.md).

## Sharing and messaging

### LocalSend

[LocalSend](https://localsend.org/) shares files and clipboard text with Android, iOS, macOS, Windows, and Linux devices on the same Wi-Fi network over port 53317. Install it first from _Install > Service > LocalSend_ (`reynard software install localsend`), then open the Share menu with `Super + Ctrl + S` (_Trigger > Share_):

- **Clipboard** sends your current clipboard as a text file.
- **File** and **Folder** open a picker and send the selection.
- **Receive** opens the LocalSend window to accept incoming transfers.

The same options work from a terminal via `reynard share clipboard`, `reynard share file [path]`, and `reynard share folder [path]`, or from Stash's right-click context menu.

Reynard's firewall lets LocalSend receive without any setup. To close its port, run `sudo firewall-cmd --permanent --policy=localsend --remove-service=localsend && sudo firewall-cmd --reload`.

### Signal

[Signal](https://signal.org/) can be installed from _Install > Service > Signal_ (`reynard software install signal`) and launched from the Reynard menu or app launcher (`Super + Alt + Space`).

## Theming

### Albino

Albino extracts color palettes from any wallpaper and builds a cohesive Reynard theme ready for desktop apps, shell panels, terminals, and editors. See [making your own theme](43-making-your-own-theme.md).
