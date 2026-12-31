# kit-status

A status bar that costs next to nothing, for Reynard's Tiny (`reynard system reboot tiny`), where Hyprland runs without the shell. It is the Reynard bar cut down to what Tiny needs: the logo and, once two are in use, the workspaces on the left, the time in the middle (`18:26`), and the battery percentage on the right on machines that have one, in the current theme's colors.

It is a plain Wayland client with no toolkit: a layer-shell surface on every monitor, text drawn with FreeType into shared memory. It takes about 70 KB on disk and about 1 MB of memory of its own, and wakes only when something it shows changes: Hyprland's event socket for the workspaces, the turn of each minute for the time and the battery, and inotify for a theme switch or a workspace's layout.

```
kit-status
```

Clicking a workspace focuses it, and clicking the one shown cycles its layout, as on the Reynard bar. Tiny has no menu, so the logo opens the default terminal, or the default browser on a right click.

Build with `make` (needs `wayland`, `wayland-protocols`, `freetype2`, `pixman` and a C compiler) and install with `make install`.

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
