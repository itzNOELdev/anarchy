# Browsers

Anarchy ships with [Helium](https://helium.computer/) as the default browser. `Super + Shift + Return` (or `Super + Shift + B`) opens Helium, and `Super + Shift + Alt + B` opens a private window. Web pages and [web apps](19-web-apps.md) follow your Chromium-family managed policies and extensions when running in Chromium-based browsers.

If you prefer another browser, open _Install > Browser_ in the Anarchy menu (`Super + Space`) to install Chromium, Google Chrome, Edge, Brave, Brave Origin, Firefox, [Zen](https://zen-browser.app/), or [Ladybird](https://ladybird.org/) via Flatpak.

## Making one the default

Installing a browser doesn't promote it. To switch your default browser, go to _Setup > Defaults > Browser_ and pick one (Helium, Chromium, Google Chrome, Brave, Brave Origin, Edge, Firefox, Zen, or Ladybird), or run:

```bash
anarchy default browser firefox
```

Run `anarchy default browser` with no argument to print the current default. This updates the system default across hotkeys, XDG MIME handlers, and links clicked inside apps or terminals.

## Copy URL and Download Video

Helium, Chromium, Edge, Brave and Brave Origin come with these extensions, whether the browser is installed from the Anarchy menu, as a Flatpak or as a package. You can turn any of them off on the browser's extensions page.

**Copy URL** puts the current tab's address on your clipboard with `Alt + Shift + L` and triggers an Anarchy notification so it lands in [clipboard history](11-unified-clipboard-history.md).

**Download Video** grabs the video playing on the active page with `Alt + Shift + D` via [yt-dlp](https://github.com/yt-dlp/yt-dlp) into `~/Videos` (override with `ANARCHY_YTDLP_DIR`). A notification follows the download with its name and size, and plays the video when you click it at the end. If the download fails, it says why and offers to try again.

**WhatsApp Slim** styles WhatsApp Web to follow your Anarchy theme and collapses its sidebar when narrow.

## Themes

Helium, Google Chrome, Chromium, Edge, Brave, Brave Origin, Firefox and Zen change colour with your theme right away. Edge shows a bar saying it installed a theme, which you can close. Ladybird only follows light and dark.

A theme you pick in Firefox, or a colour you give a Zen space, stays as you set it. To keep Anarchy's colours out of either one, run `anarchy toggle skip-firefox-theme-changes` or `anarchy toggle skip-zen-theme-changes`, then switch themes.

## Google Chrome

Google Chrome can run your web apps. It only takes extensions from its own store, so it gets none of the ones above.

## Brave Origin

Brave Origin is a pared-down Brave: the same ad and tracker blocking, with most of the other features removed. It's free on Linux, and asks once when you first open it. It comes from [FlatPark](https://flatpark.org/), a young, community-run Flatpak source, so it's marked experimental. It can run your web apps and has the extensions above.

## Firefox and Zen

Firefox and Zen run natively on Wayland for crisp fractional scaling and smooth trackpad scrolling, without the Chromium extensions above.

## Ladybird

Ladybird is an experimental browser written from scratch, installed via Flatpak (`org.ladybird.Ladybird`) without extensions or policies. `Super + Shift + Alt + B` launches it with a temporary profile deleted on exit.

## Removing optional browsers

Any browser installed via _Install > Browser_ (Chromium, Google Chrome, Brave, Brave Origin, Edge, Firefox, Zen, Ladybird) can be removed under _Remove > Browser_ (`anarchy software remove <id>`). Helium is part of the OS image and stays.
