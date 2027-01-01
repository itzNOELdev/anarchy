# Files

![Files showing a folder of photos in the grid](docs/grid.png)

Files (`stash`) is Reynard's file manager. It's one quiet window that follows your Reynard theme, works from the keyboard, and never crawls your home folder in the background: folders are read when you open them, and thumbnails are made when a tile needs one, shared with every other app through `~/.cache/thumbnails`.

- **Three views**: Finder-style columns, a list that opens folders in place as a tree, and a grid with real previews. Ctrl+1/2/3 switches.
- **Space previews** pictures (pan, zoom, rotate 90°), video and audio (autoplay off by default, metadata, seek controls), PDFs (search, zoom, page navigation, selectable text), Markdown (Rendered/Source toggle), CSV/TSV (scrollable table), JSON (collapsible tree), HTML (safe plain text only), local fonts (live editable specimen), text/code (find bar, line numbers, UTF-8/Latin-1 fallback), folders, and a read-only **Archive Browser** (hierarchy navigation, filter, unsafe-member rejection, and selective extraction) in their own isolated process.
- **The sidebar** holds everything in your home folder, Stash-pinned folders, Recents, Trash with restore, your drives, and the machines on your tailnet, which open over SFTP.
- **Network** in the sidebar or Ctrl+K opens server connections. Enter `smb://nas/share`, a Windows UNC path, `sftp://user@host`, `davs://host/path`, or an NFS export. Save an address for later or open it directly. Enter credentials only in the sign-in prompt. Connected GVfs shares can be opened or disconnected here. Stash needs gvfs-fuse and the matching GVfs backends.
- **LocalSend** in the sidebar or Ctrl+Shift+K opens nearby sharing. Select files or folders first, or use Share → LocalSend from their context menu. Choose a device to send. To receive, keep the dialog open and review the sender, address, filenames and size before accepting. Stash saves to Downloads, keeps duplicate names separate and puts nested transfers in a new folder. Closing the dialog ends discovery and cancels pending work.
- **Right-click** (or Alt+Enter) to open with another app, rename, duplicate, compress, share by Dropbox link, Taildrop or LocalSend, and delete. Copy and paste work with other apps, and nothing is ever overwritten.
- **Tabs** keep multiple folders open inside either pane. Press **Ctrl+T** for a new tab, **Ctrl+Tab** / **Ctrl+PageDown** to cycle, **Ctrl+Shift+PageUp/Down** to reorder, **Ctrl+Shift+T** to reopen a closed tab, and middle-click folders or bookmarks to open them in the background. The tab strip stays hidden while a pane has a single unpinned tab. Pin tabs, duplicate them, drag them between panes or windows, or detach them from the tab menu.
- **Split** the window in two with **Ctrl+Alt+N** to compare or move things between folders. Right-click the divider between panes to stack panes vertically, swap tab groups, reset ratios, link navigation across matching subfolders, or open a read-only **Compare Folders** summary. In narrow windows, one pane fills the view with a switch button for the other.
- **Shelf** gathers references from multiple folders and windows without touching originals or your clipboard. Right-click items and choose **Add to Shelf** (or drag them onto the Shelf count pill). Revalidate, pin safe local references, reorder, compress, send with LocalSend, or **Copy Here** / **Move Here** into the active folder.
- **Clipboard & content drops** show a contextual copied/cut bar with inspect and clear actions, add **Copy As** (Names, Paths, Relative Paths, File URLs) and **Paste as Symbolic Links**, and safely prompt for a filename when dropping images (PNG), plain text, or remote links (plain `.url` files, never auto-fetched or executable).
- **Command palette & preferences** open with **Ctrl+Shift+P** and **Ctrl+,**. Search and invoke any Stash action with exact/prefix/fuzzy ranking and disabled reasons, switch between **Anarchy**, **Vim / Yazi**, **Finder**, **Windows Explorer**, **Commander**, and **Custom** keymap profiles with effect previews and conflict diagnostics, and reorder or hide optional context-menu actions while keeping essential recovery actions visible.
- **Structured search, tags & smart folders** add `ext:`, `type:`, `tag:`, `path:`, `content:` (bounded plain text), `size:` (decimal SI vs binary IEC), `modified:` / `created:` (calendar boundaries), `is:empty`, negation, inline filter warnings, scope switching (`here` / `below` / `home`), and an explicit partial-results banner with **Continue** and **Refine**. Tags track files by device and inode (with opt-in `user.xdg.tags` writes), and Smart Folders save rules only without duplicating files.
- **Customizable sidebar & appearance** let you hide or restore default sidebar sections, add custom sections with rich bookmarks, override display labels and safe local folder colors, switch row density (`compact`, `standard`, `comfortable`), toggle an icon-only compact sidebar, and enter distraction-free mode with **Ctrl+Shift+F**.
- **Operations Center & advanced actions** open with **Ctrl+Shift+O** (or the active-jobs pill). Track active, queued, attention-needed, failed and completed jobs across windows with smoothed rate/ETA, side-by-side conflict resolution, recent **Copy To** destinations, **New Folder with Selection**, **Symbolic Link** / **Hard Link** creation, **Copy Folder Structure Only**, streaming **SHA-256** checksums, recursive folder comparison with content verification, a 3-stage **Find Duplicates** scanner (feeding `is:duplicate` in search while distinguishing hard links from separate copies), and batch rename with regex, case transforms, step numbering, and per-row exclusion.
- **Optional session restore** is off by default (`startupMode = "home"`). Setting `startupMode = "restore"` saves safe local tabs, pins, split layout, ratios and views across launches, loading inactive tabs lazily.
- **Plugins** add sidebar sections, Share entries and views; Tailscale, Dropbox and the optional LocalSend app launcher are plugins too. [docs/plugins.md](docs/plugins.md) shows how to write one.

| Columns | Preview |
| --- | --- |
| ![The column view, four folders deep](docs/columns.png) | ![A photo in the preview window](docs/preview.png) |

## Working with folders

Drag a divider to resize the sidebar or a column. Files remembers the sidebar width and the column proportions for each layout. Double-click a divider to reset the sidebar or the current column layout. In a narrow window, click a vertical folder name to return to that folder. Scroll horizontally to reach older folders.

Drag folders to reorder them within Home or Pinned. The right-click menu also offers Move Up and Move Down. The sort button at the bottom of the sidebar sets the order for the current folder, including reverse name and kind order, smallest first and both date directions.

Type over the files to filter the current folder. Three or more letters or digits can match in order with gaps, so `bch` finds `beach`. Add `ext:jpg,png` to limit the file types. Click the scope label to include or exclude subfolders. Escape ends the search. Click empty space in the path bar to enter a path.

Right-click empty space and choose **New Document** for an empty file or a copy of a file from your Templates folder. The menu includes templates in subfolders. The arrow beside **Open** in a file preview lets you choose another application for just that launch.

Select several items and press **F2** to preview a batch rename. Find and replace applies to the name before the extension. Use `{name}` for that name, `{n}` for a sequence number in display order and `{date}` for the modification date. For example, `Trip-{n}-{name}` turns `Beach.jpg` into `Trip-01-Beach.jpg`. Ctrl+Z undoes the batch.

## Keys

| Key | Does |
| --- | --- |
| Arrows, ⏎ | Move, open |
| Space | Preview |
| Backspace, Alt+← / Alt+→ | Up, back, forward |
| Ctrl+L | Type a path |
| Type a name | Show only what matches here |
| / or Ctrl+F | Search here and below |
| Ctrl+I | Invert selection |
| Ctrl+C / X / V | Copy, cut, paste |
| F2, Delete | Rename, move to the trash |
| Ctrl+Shift+N | New folder |
| Ctrl+P | Pin the folder |
| Ctrl+T, Ctrl+Shift+T | New tab, reopen closed tab |
| Ctrl+Tab / Ctrl+Shift+Tab | Next or previous tab |
| Ctrl+PageDown / Ctrl+PageUp | Step tabs in strip order |
| Ctrl+Shift+PageDown / PageUp | Reorder tab within group |
| Ctrl+N, Ctrl+Alt+N | New window, split |
| Ctrl+W | Close tab or right pane |
| Tab, Shift+Tab | Sidebar, panes and details |
| ? | Every other shortcut |

## Open and save dialogs

Files can also be the Open and Save dialog in other apps. `stash chooser` is a file chooser for xdg-desktop-portal, which apps like Firefox, Chromium and every Flatpak ask for their dialogs. To use it, put this in `~/.config/xdg-desktop-portal/hyprland-portals.conf`:

```ini
[preferred]
default=hyprland;gtk
org.freedesktop.impl.portal.FileChooser=stash
```

Then `systemctl --user restart xdg-desktop-portal`. A dialog is then a Files window, with a bar along the bottom for the name to save under, Cancel and the button that answers. When the app offers a choice of filters (Images, All files), they're under the funnel beside the view buttons, or Ctrl+F. ⏎ on a file or a double click picks it, Ctrl+⏎ answers from anywhere, and Escape or closing the window cancels.

Its windows have their own app id, `stash-chooser`, and open at 875×600, the size Reynard gives its floating windows. To float and center them the way Reynard does GTK's dialogs, add this to `~/.config/hypr/hyprland.lua`:

```lua
o.window("stash-chooser", { tag = "+floating-window" })
```

| Open | Save |
| --- | --- |
| ![Open, in Pictures with the app's Images filter](docs/chooser-open.png) | ![Save, with the name selected up to its extension](docs/chooser-save.png) |

Two things it leaves out. Some apps add their own choices to a dialog (an encoding, say); those aren't shown, and the app keeps its defaults. And the dialog isn't attached to the app's window: it opens as a window of its own, not over the app.


The built-in [LocalSend v2](https://github.com/localsend/protocol) integration uses encrypted HTTPS transfers and IPv4 multicast. Enable encryption on the other device and use the same trusted local network. If discovery is blocked, check multicast and the LocalSend port (53317 by default). Device names are self-reported. The helper requires Python 3, aiohttp and OpenSSL. It supports up to 2,000 regular files per transfer. Symlinks, special files and empty folders cannot be sent.

Stash is C++ and Qt Quick. `bin/build` compiles it into `build/stash`, and `bin/test` runs the tests. Every Reynard image ships it, packaged by `stash/build.sh` in [reynard-linux/packages](https://github.com/reynard-linux/packages).

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
