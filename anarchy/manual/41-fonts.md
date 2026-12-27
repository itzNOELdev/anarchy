# Fonts

Anarchy uses one monospace font for everything: the terminals, the top bar, GNOME apps, Flatpak apps, and the code editors (VS Code, VSCodium, Grok Build, RSCode, Zed and Sublime Text). Out of the box that's JetBrainsMono Nerd Font.

The menu and Settings offer the Nerd Fonts you have, since the desktop and Neovim draw their icons from the font. To use another one, find it with `anarchy font list --all` and set it with `anarchy font set`.

![Neovim showing Ruby code in JetBrainsMono Nerd Font](images/fonts-jetbrainsmono.webp)

Change it under _Appearance > Font_ in the Anarchy menu (`Super + Space`).

Install other popular programming fonts in Settings, under _Fonts > More Fonts_, which _Manage Fonts_ below the menu's list opens: Cascadia Mono, Meslo LG Mono, Fira Code, Victor Code, Bitstream Vera Mono, Iosevka, and Maple Mono CN are all one click away. They come in their Nerd Font versions, which add the icon glyphs the top bar and terminal rely on. Installing one also switches the whole system to it, and you can switch back any time under _Appearance > Font_.

## Chinese, Japanese, and Korean

Chinese, Japanese, and Korean share many characters but draw some of them differently, so the same character looks right to one reader and foreign to another. Adding an input method for one of these languages sets the matching forms for you.

To choose them yourself, run `anarchy font cjk` in a terminal with one of these:

| Argument | Forms |
| --- | --- |
| `jp` | Japanese |
| `kr` | Korean |
| `sc` | Simplified Chinese |
| `tc` | Traditional Chinese (Taiwan) |
| `hk` | Traditional Chinese (Hong Kong) |
| `default` | The system's choice, which is Japanese forms |

Text that a web page or document marks with its own language keeps that language's forms whatever you set.

For a terminal that shows Chinese, use Maple Mono CN. It draws Han characters itself, each exactly two cells wide, in the same style as its Latin letters and icons.

Maple Mono CN always draws Han characters in mainland China's forms. So wherever it's your monospace font, monospace Han text looks its way, and neither the forms setting above nor a page's own language tag changes that. Those only reach the other fonts.
