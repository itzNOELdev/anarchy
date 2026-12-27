# Desktop polish: seventeen fixes and additions

Agreed on 27 December 2026 from renders. Each part is its own commit or few, tested before it lands. Nothing is pushed until asked.

## Bugs

1. **Boot roll.** On NVIDIA nothing can hold the splash's picture, and the holder's end took the splash down three seconds early. Only a holder that held a picture takes it down.
2. **VS Code's restart badge.** The generated theme extension keeps one version and ships a dark and a light theme; a switch rewrites the colors in place.
3. **Dock input.** The input region follows the dock when only the dock's own place in its window changes, as it does with little or no magnification.
4. **Terminals.** Fonts, Tailscale and the theme, icon set and screensaver updates started from Settings run in the background with a notification, and in a terminal with Ctrl. What asks for a password or a choice keeps its terminal.
5. **Menu width.** Home and Appearance are both 300. Match App Icons loses its flask in the menu; Settings still marks it experimental.

## Looks

6. **Papercraft corners.** Tiles go from a 23% corner back to 7.5%. The drawings stay.
7. **Theme previews.** A drawn `preview.png` for all 50 themes from one generator: a bar, an editor, a file list and a chart in the theme's colors on its wallpaper. Settings falls back to the first wallpaper for a theme without one.
8. **Pickers.** Cards stand straight and follow the theme's rounding. Under the theme card stand the recolored icons, left, and the palette, right.
9. **Menu.** The card glides to its new height with its top edge still, and the search line says nothing until something is typed.
10. **Ellipses.** Gone from labels, buttons and prompts. What is running shows moving dots, which stand still with animations off.

## Settings and features

11. **Dock padding.** `anarchy dock padding`, the dock's own menu, and Settings.
12. **Nerd Fonts only** in `anarchy font list`, the menu and Settings.
13. **The font everywhere.** GNOME's monospace font, the VS Code family, Zed and Sublime Text follow it, and Flatpak apps can read the font setting.
14. **Workspaces.** How many the bar always shows (1 to 10, 5 by default), and a layout and a wallpaper for each, all optional, in Settings and as commands. A workspace has its own wallpaper only once it is given one.
15. **Launcher.** Four styles beside the present grid: compact (the default), list, details and drawer, with the icon size, columns, recent apps, categories and names to choose.
