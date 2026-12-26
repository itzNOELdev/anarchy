# Themes

A theme sets the colors and background of the whole system at once. Anarchy comes with fifty beautiful themes — twenty-five light and twenty-five dark. You can select between them via _Appearance > Theme > Choose_ in the Anarchy menu (`Super + Space`) or hop directly to the theme selector using `Super + Ctrl + T`.

Each theme styles the desktop, terminal, Neovim, Activity Monitor (btop), [your browser](18-browsers.md#themes), and the entire Anarchy shell: top bar, menu, notifications, volume and brightness popups, and the lock screen. For Obsidian, you must manually select the Anarchy theme via _Appearance > Themes_ inside the app.

Installed apps follow along too: the [editors](31-development-tools.md), GTK and Qt apps, OBS Studio, Kdenlive, Heroic, mpv and imv. Most change while they are open, Vim and Emacs once you go back to their window, and Haruna, Fedora Media Writer, Heroic, mpv and imv the next time you open them. Kdenlive needs that once, after the first theme you switch to, and changes while it is open from then on. If you picked a theme inside OBS Studio or Heroic, it stays; choose Anarchy there to follow the desktop.

If an app crashes when you switch themes while it is open, name it in `~/.config/anarchy/theme-live.skips`, for example `qt org.kde.kate`, or `gtk4 org.gnome.Calculator` for a GNOME app. It then keeps its old colors until you open it again, and a notification tells you so. Fedora Media Writer is on the list already.

Themes have a set of background images that you can pick between using `Super + Ctrl + W`. See [backgrounds](40-backgrounds.md) for adding your own.

You can also install a theme someone has shared as a git repo, or [make your own theme](43-making-your-own-theme.md).

### Mouse cursors

Open _Appearance > Cursors > Choose_ to preview the sets in your current colors. **Kite**, the default, has a folded pointer and a spinning ring. It follows your colors when you change themes. Pick **Adwaita** to return to the standard cursor.

Cursor themes you install yourself, from a package or into `~/.local/share/icons`, show up in the same picker with their own preview. They keep their own colors.

You can also run `anarchy cursors list`, `anarchy cursors current` and `anarchy cursors set Kite`. Install a set from a Git repository under _Appearance > Cursors > Install_ or with `anarchy cursors install <git-url>`. To remove one, use _Appearance > Cursors > Remove_ or `anarchy cursors remove <name>`. Removing the active set brings back Kite.

The desktop pointer changes immediately. If a window still shows the previous pointer, quit and reopen the app from the launcher. Qt, Electron, XWayland and Flatpak apps can keep the cursor they loaded at startup. A terminal you already had open can pass the previous choice on to its children.

### App icons

The icons in the app launcher and dock are drawn in the colors of your theme, so they change along with it. They come from an icon set, which you pick separately from the theme under _Appearance > Icons > Choose_, from previews of each set, the same way you pick a theme:

- _Papercraft_ is the default: everything that comes installed, drawn in one style. Apps known by their logo, like Chromium, Spotify, or YouTube, keep its shape and take on the theme's colors.
- _Original_ shows every app with the icon its maker gave it.

#### Installing and making icon sets

You can install an icon set someone else has made with _Appearance > Icons > Install_ (or `anarchy icons install <git url>`), and remove it again under _Appearance > Icons > Remove_. _Appearance > Icons > Update_ fetches the latest version of the sets you have installed.

To make your own, put your icons in `~/.config/anarchy/icons/<name>/`, one file per app, named after the `Icon=` line of the app's `.desktop` file (its launcher entry):

- A file ending in `.svg` is shown as it is.
- A file ending in `.svg.tpl` is drawn in the theme's colors: write `{{ icon_main }}`, `{{ icon_mark }}`, `{{ icon_paper }}`, `{{ icon_body }}`, `{{ icon_edge }}`, `{{ icon_ink }}`, `{{ icon_shadow }}`, `{{ icon_red }}` or `{{ icon_orange }}` where a color goes.
- Add a `preview.png` to show your set in the picker. Without one, Anarchy draws a preview from your icons.

The default set in `/usr/share/anarchy/icons/papercraft/` is a good place to start from. To change a single icon of the default set, put your version in `~/.config/anarchy/icons/papercraft/`.

### Boot and login

The screen that asks for your drive password when the computer starts, and the login screen, follow the theme too. Every time you switch themes, they pick up its background, text, accent, and red colors, so there's no separate unlock design to pick. On Apple Silicon Macs, the drive password screen keeps Anarchy's default look whatever the theme.

![The drive password screen in three themes, each with the Anarchy logo and password field in that theme's colors](images/themes-login.webp)

### The themes

Dark: Berserk Eclipse, Catppuccin, Cowboy Bebop, Cyberpunk, Darkroom, Demon Slayer, Ethereal, Evangelion, Everforest, Fullmetal Alchemist, Gruvbox, Hackerman, Jade Horse, Kanagawa, Lumon, Miasma, Nightwire, Nord, Null, Ristretto, Ronin, Solitude, Starship, Tokyo Night, Vantablack.

Light: Catppuccin Latte, Dragonfruit, Flexoki, Frieren, Hardcourt, Herbarium, Lemon, Newsprint, One Piece, Overcast, Papaya, Peach Fuzz, Pokemon, Rose Pine, Saffron, Sailor Moon, Sea Glass, Signal Paper, Spirited Away, Spy X Family, Sulfur, Tilework, Violet Evergarden, White, Your Name.
