# Themes

A theme sets the colors and background of the whole system at once. Reynard comes with 25 themes: ten dark, ten light, and five that are both. You can select between them via _Appearance > Theme_ in the Reynard menu (`Super + Space`) or hop directly to the theme selector using `Super + Ctrl + T`.

Each theme styles the desktop, terminal, Neovim, Activity Monitor (btop), [your browser](18-browsers.md#themes), and the entire Reynard shell: top bar, menu, notifications, volume and brightness popups, and the lock screen. For Obsidian, you must manually select the Reynard theme via _Appearance > Themes_ inside the app.

Installed apps follow along too: the [editors](31-development-tools.md), GTK and Qt apps, OBS Studio, Kdenlive, Heroic, mpv and imv. Most change while they are open, Vim and Emacs once you go back to their window, and Haruna, Fedora Media Writer, Heroic, mpv and imv the next time you open them. Kdenlive needs that once, after the first theme you switch to, and changes while it is open from then on. If you picked a theme inside OBS Studio or Heroic, it stays; choose Reynard there to follow the desktop.

If an app crashes when you switch themes while it is open, name it in `~/.config/reynard/theme-live.skips`, for example `qt org.kde.kate`, or `gtk4 org.gnome.Calculator` for a GNOME app. It then keeps its old colors until you open it again, and a notification tells you so. Fedora Media Writer is on the list already.

### Dark, light or auto

Catppuccin, Everforest, GitHub, Gruvbox and Rosé Pine have a dark and a light half. In the theme picker, a switch under their name chooses between **Dark**, **Light** and **Auto**: click it, or use the up and down arrow keys.

With Auto, the theme is light from sunrise and dark from sunset. Reynard works out both for the city of your time zone, without looking anything up online. To choose the times yourself, open Settings and go to _Appearance > Themes_. If you are watching a film or playing a game fullscreen, the change waits until you leave it.

The other themes are only ever dark or light, and the switch doesn't show for them.

### Backgrounds

Themes have a set of background images that you can pick between using `Super + Ctrl + W`. See [backgrounds](40-backgrounds.md) for adding your own.

You can also install a theme someone has shared as a git repo, in Settings under _Appearance > Themes_, or [make your own theme](43-making-your-own-theme.md).

### Mouse cursors

Open Settings and go to _Appearance > Mouse Cursors_ to preview the sets in your current colors. **Kite**, the default, has a folded pointer and a spinning ring. It follows your colors when you change themes. Pick **Adwaita** to return to the standard cursor.

Cursor themes you install yourself, from a package or into `~/.local/share/icons`, show up in the same place with their own preview. They keep their own colors.

You can also run `reynard cursors list`, `reynard cursors current` and `reynard cursors set Kite`. Install a set from a Git repository on the same page or with `reynard cursors install <git-url>`. To remove one, use that page or `reynard cursors remove <name>`. Removing the active set brings back Kite.

**Lost the cursor? Shake the mouse.** The cursor grows until you stop, then shrinks back. On the same page you can turn this off, choose how large it gets and how hard you have to shake, or pick an effect that makes the cursor tilt, rotate or stretch as you move it. All of it pauses in fullscreen apps. From a terminal, use `reynard cursors shake off`, `reynard cursors shake size 5` or `reynard cursors effect tilt`.

The desktop pointer changes immediately. If a window still shows the previous pointer, quit and reopen the app from the launcher. Qt, Electron, XWayland and Flatpak apps can keep the cursor they loaded at startup. A terminal you already had open can pass the previous choice on to its children.

### App icons

The icons in the app launcher and dock are drawn in the colors of your theme, so they change along with it. They come from an icon set, which you pick separately from the theme under _Appearance > Icons_, from previews of each set, the same way you pick a theme:

- _Papercraft_ is the default: everything that comes installed, drawn in one style. Apps known by their logo, like Chromium, Spotify, or YouTube, keep its shape and take on the theme's colors.
- _Original_ shows every app with the icon its maker gave it.

#### Matching other apps to your theme (experimental)

Papercraft draws about 200 of the most popular Flatpak apps, from GIMP to VLC. An app it has no drawing for keeps the icon its maker gave it. Turn on _Appearance > Match App Icons_ in the Reynard menu, and Reynard recolors those icons for your theme in the launcher, the dock, app search and titlebars. The apps' own icon files stay as they are, and turning it off brings every icon back at once.

This is new and off by default. Most icons come out well, but a very colorful one may look a little off. To leave an app alone, right-click it in the dock or the app launcher and pick _Keep Original Icon_; _Match Icon to Theme_ in the same place undoes that. Settings has the switch as well, under _Appearance > Icon Sets_, with a list of the apps you left alone.

It works with Papercraft, and with any set that asks for it. On other sets the switch is hidden in the menu and greyed out in Settings.

From a terminal: `reynard icons match on`, `reynard icons match off`, and `reynard icons match skip <app>`.

#### Installing and making icon sets

You can install an icon set someone else has made in Settings, under _Appearance > Icon Sets_ (or with `reynard icons install <git url>`). The same page updates and removes the sets you have installed.

To make your own, put your icons in `~/.config/reynard/icons/<name>/`, one file per app, named after the `Icon=` line of the app's `.desktop` file (its launcher entry):

- A file ending in `.svg` is shown as it is.
- A file ending in `.svg.tpl` is drawn in the theme's colors: write `{{ icon_main }}`, `{{ icon_mark }}`, `{{ icon_mark_on_main }}`, `{{ icon_on_main }}`, `{{ icon_on_paper }}`, `{{ icon_paper }}`, `{{ icon_body }}`, `{{ icon_edge }}`, `{{ icon_ink }}`, `{{ icon_shadow }}`, `{{ icon_red }}` or `{{ icon_orange }}` where a color goes.
- Add an empty file named `match-apps` if the apps your set has no icon for should be recolored when _Match App Icons_ is on. The result looks like Papercraft, so it suits sets drawn in that style.
- Add a `preview.png` to show your set in the picker. Without one, Reynard draws a preview from your icons.

The default set in `/usr/share/reynard/icons/papercraft/` is a good place to start from. To change a single icon of the default set, put your version in `~/.config/reynard/icons/papercraft/`.

### Boot and login

The screen that asks for your drive password when the computer starts, and the login screen, follow the theme too. Every time you switch themes, they pick up its background, text, accent, and red colors, so there's no separate unlock design to pick.

![The drive password screen in three themes, each with the Reynard logo and password field in that theme's colors](images/themes-login.webp)

### The themes

Dark and light: Catppuccin, Everforest, GitHub, Gruvbox, Rosé Pine.

Dark: Ayu Dark, Dracula, Kanagawa Dragon, Monokai, Nord, One Dark, Solitude, Synthwave '84, Tokyo Night, Vantablack.

Light: Dragonfruit, Flexoki, Glacier, Hardcourt, Lemon, Overcast, Peach Fuzz, Sea Glass, White, Wisteria.
