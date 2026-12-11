# Register the albino:// protocol

Use `albino://` links to open a theme, palette, or wallpaper in Albino directly from a browser.

## Quick start

Packages that include `org.anarchy.albino.url-handler.desktop` make the handler available to the desktop environment. Verify it after installing Albino:

```bash
xdg-mime query default x-scheme-handler/albino
```

The expected result is:

```text
org.anarchy.albino.url-handler.desktop
```

If the command prints nothing, register the handler for the current user:

```bash
mkdir -p ~/.local/share/applications
install -m 644 org.anarchy.albino.url-handler.desktop ~/.local/share/applications/
update-desktop-database ~/.local/share/applications
xdg-mime default org.anarchy.albino.url-handler.desktop x-scheme-handler/albino
```

Run those commands from the Albino source checkout. `make install` already performs these steps.

## Package releases

Linux packages must install the handler desktop file at:

```text
/usr/share/applications/org.anarchy.albino.url-handler.desktop
```

The file declares `MimeType=x-scheme-handler/albino;` and invokes:

```text
albino --handle-url %u
```

After installing a new package, users can set it as their default handler with:

```bash
xdg-mime default org.anarchy.albino.url-handler.desktop x-scheme-handler/albino
```

## Troubleshooting

If the handler is installed but links still do not open, rerun the desktop database update and default-association command above. Some browsers cache protocol-handler choices, so restart the browser after changing the association. See [Web Handler](web-handler.md) for supported link parameters and security guidance.
