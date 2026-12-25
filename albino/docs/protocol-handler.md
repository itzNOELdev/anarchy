# Register the `albino://` Protocol

Use `albino://` links to open a theme, color palette, or wallpaper in Albino directly from a browser.

## Automatic Registration

When Albino starts it checks `xdg-mime query default x-scheme-handler/albino` and registers `org.anarchy.albino.url-handler.desktop` automatically if no handler is set. `make install` also registers it.

## Verify Registration

```bash
xdg-mime query default x-scheme-handler/albino
```

Expected output:

```text
org.anarchy.albino.url-handler.desktop
```

## Manual Registration

If the command prints nothing, register the handler from a source checkout:

```bash
mkdir -p ~/.local/share/applications
install -m 644 org.anarchy.albino.url-handler.desktop ~/.local/share/applications/
update-desktop-database ~/.local/share/applications
xdg-mime default org.anarchy.albino.url-handler.desktop x-scheme-handler/albino
```

## Packaging

The Anarchy image has the desktop file at `/usr/share/applications/org.anarchy.albino.url-handler.desktop`. The entry declares `MimeType=x-scheme-handler/albino;` and executes `albino --handle-url %u`.

## Troubleshooting

If links do not open after installation, rerun `update-desktop-database` and `xdg-mime default` above, then restart your browser to clear cached protocol associations. See [Web Handler](web-handler.md) for link parameters and validation rules.
