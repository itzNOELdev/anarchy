# Terminal

The terminal is where you type commands, and in Anarchy you'll use it constantly. Open one with `Super + Return`.

Anarchy preinstalls three GPU/Wayland terminals: **[Ghostty](https://ghostty.org/)** (the default), **[Foot](https://codeberg.org/dnkl/foot)**, and **[Kitty](https://sw.kovidgoyal.net/kitty/)**. Switch between them anytime under _Setup > Defaults > Terminal_ (or `anarchy default terminal <ghostty|foot|kitty>`), and `Super + Return` follows your choice immediately.

## Tmux

Tmux splits one terminal into panes and windows (aka tabs), and keeps them running in a session after you close the terminal window. It works identically across Ghostty, Foot, and Kitty, as well as over SSH on remote hosts.

`Super + Alt + Return` opens Tmux in a fresh terminal (creating or reattaching to the `Work` session). Closing that terminal leaves the session running in the background.

Most Tmux hotkeys start with the prefix key: press `Ctrl + Space`, let go, then press the next key (for example `Ctrl + Space` then `s` lists active sessions). Keep [the cheatsheet](10-hotkeys.md#tmux) handy via `Super + Alt + K`.

## Tmux layout functions

Anarchy ships with four shell functions for instant multi-pane layouts inside Tmux (see [shell functions](28-shell-functions.md#dev-layouts)):

- `tdl [agent]`: three-way IDE split with `$EDITOR` on the left, an [AI agent](32-ai.md) on the right (such as `c` for opencode or `cx` for Claude Code), and a shell pane below (`tdl c cx` opens two agents stacked). Set your terminal editor (`nvim`, `hx`, `vim`) under _Setup > Defaults > Editor_.

![The tdl layout: editor on the left, an agent on the right, and a terminal along the bottom](images/tmux-tdl.webp)

![The tdl layout with two agents stacked on the right](images/tmux-tdl2.webp)

- `tds`: four-way square with Neovim, `hunk diff --watch`, shell, and opencode (requires Hunk and OpenCode from _Install_).
- `tdlm [agent]`: creates a `tdl` window for every subdirectory in the current directory (`Alt + 1/2/3/...` switches windows).

![The tdlm layout with one tmux window per project folder](images/tmux-tdlm.webp)

- `tsl [panes] [command]`: launches a grid of tiled panes running the same command (great for running multiple agents side by side).

![The tsl layout with four agents in a grid](images/tmux-tsl.webp)
