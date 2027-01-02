---
name: reynard-make-theme
description: >
  Make a new Reynard theme from a look, mood, or inspiration: a dark.toml or light.toml palette (or both) that every app's colors are generated from, and two to four wallpapers downloaded (never drawn), in ~/.config/reynard/themes/<slug>/, checked with reynard agent look theme and then applied. Also covers what a theme shared as a git repo may ship. Use when asked to make, create, or design a theme or color scheme. Switching to, tweaking, or forking an existing theme, backgrounds for one, and fonts belong to the reynard skill. Triggers: make a theme, new theme, custom theme, color scheme, palette, theme inspired by, publish a theme.
---

# Making a Reynard Theme

A theme is a directory in `~/.config/reynard/themes/<slug>/` (the slug becomes the name: `tea-house` shows as "Tea House") with two things in it:

- `dark.toml` or `light.toml`, the palette. The file's name says which it is. A theme can have both, and the user then switches between them or has it follow the day; make the second one only when asked. Reynard generates every app's colors from the palette when the theme is applied: terminals, btop, Hyprland borders, Neovim, VS Code, the shell, the keyboard backlight, the boot splash, the login screen and the rest (from `$REYNARD_PATH/default/themed/*.tpl`). Don't write files for apps: a file the theme ships replaces the generated one. If the folder's name doesn't make the right title, add `name = "Rosé Pine"` at the top.
- `backgrounds/`, two to four wallpapers named `1-<name>.jpg`, `2-<name>.jpg`, and so on, each at least 1920x1080. A theme with both halves keeps each half's own in `dark/backgrounds/` and `light/backgrounds/`.

1. Copy the `dark.toml` or `light.toml` of a stock theme from `/usr/share/reynard/themes/` and change its values. It must keep every one of the 32 keys: `accent`, `selection`, `selection_foreground`, `muted`, `cursor`, `active_border`, `active_border_end`, `inactive_border`, `icon_main`, `icon_mark`, `background`, `dark_background`, `darker_background`, `lighter_background`, `foreground`, `dark_foreground`, `light_foreground`, `bright_foreground`, `red`, `yellow`, `green`, `cyan`, `blue`, `magenta`, `orange`, `brown`, and `bright_` versions of red through magenta. Keep body text readable: `foreground` on `background` at 7:1 contrast or more, `accent` and the colors at 3:1 or more, and `selection_foreground` on `selection` at 4.5:1 or more. The focused window's border blends from `active_border` to `active_border_end`; `inactive_border` is every other window's, so keep it quiet but visible on `background`. The app and folder icons are drawn in `icon_main`, normally the accent (in a light theme a lighter shade of it, about 3.5:1 on `background`, or the icons look heavy), with `icon_mark` as the highlight on it: a second color the theme is known for, easy to tell from the first.
2. Download photographs or artwork for the backgrounds. Never draw them with ImageMagick or code: generated scenes come out as blurry blobs. Wallhaven's API searches wallpapers by short tag and needs no key; `categories=100` keeps to general images (no anime), and `+` joins words:

   ```bash
   mkdir -p /tmp/candidates && cd /tmp/candidates
   for q in lantern+night misty+temple paper+lantern; do
     curl -s "https://wallhaven.cc/api/v1/search?q=$q&categories=100&purity=100&atleast=1920x1080&ratios=landscape&sorting=relevance" \
       | jq -r '.data[:4][].path'
   done | while read -r url; do curl -sLO "$url"; done
   ```

   Use one or two words per query, and change the queries until the results fit. Then look at all the candidates at once, with each file's name under it, and pick by eye. Numbers like brightness can't tell a lantern from a cartoon:

   ```bash
   magick montage -font "$(fc-match -f '%{file}' sans)" -label '%f' /tmp/candidates/* -resize 480x270^ -gravity center -extent 480x270 -geometry +4+4 -tile 4x -depth 8 -quality 85 /tmp/candidates.jpg
   ```

   Open `/tmp/candidates.jpg` and look at it (a JPEG, so a sheet of thirty stays small enough to view). Copy the two to four that fit the theme's mood and colors into `backgrounds/` as `1-<name>.jpg`, `2-<name>.jpg`, and so on.
3. Look at the result before calling it done. `reynard agent look theme ~/.config/reynard/themes/<slug>` draws the theme as a desktop (the first background, the bar, a terminal and a window in its colors) without applying it, checks the palette's keys and contrast and the backgrounds' size, and prints the image's path. Open the image, fix every problem it lists and any color that clashes with the background, and run it again until it's clean.
4. When done with the theme, run `reynard theme set "Name of new theme"`.

## What a Theme Installed From a Repo May Not Contain

A theme the user wrote by hand in `~/.config/reynard/themes` is unrestricted, as
are Reynard's own themes. From a theme cloned by `reynard theme install`, Reynard
drops only what runs code: any `*.lua` (Hyprland requires a theme's
`hyprland.lua` at login, Neovim loads `neovim.lua` at startup)
and the terminal configs `alacritty.toml`, `foot.ini`, `ghostty.conf` and
`kitty.conf` (each names the program the terminal launches). Those are regenerated from the theme's colors
through `$REYNARD_PATH/default/themed/*.tpl`, and named on stderr.

Everything else a cloned theme ships is kept, including `btop.theme`,
`chromium.theme`, `helix.toml`, `keyboard.rgb` and `shell.toml`.
Reynard tells a cloned theme from the user's own by the `.git` directory a clone
leaves behind.
