# Spoor

Spoor is Reynard's single-binary Rust (`edition = "2024"`, `#![forbid(unsafe_code)]`) session save and restore engine for Hyprland.

Hyprland's Lua side (`reynard/default/hypr/session.lua` and `reopen.lua`) tracks open windows and places restored ones; Spoor handles everything outside the compositor: process and terminal inspection, desktop entry matching, browser resume safety, agent conversation detection, command replay guards, and app launching.

## Modules

- `format.rs` — session file `%XX` encoding/decoding, atomic writes, plain-file reads (`O_NOFOLLOW | O_NONBLOCK`), safe browser preference swaps, shell quoting, and URL helpers.
- `safety.rs` — dangerous-command, root-wrapper, secret-redaction, runner, and terminal program rules.
- `config.rs` — XDG paths, `session-extras.json` merging, user rules, replay levels, loop detection, and saved-session lifecycle.
- `proc_info.rs` — `/proc` walking, `termios` full-screen detection, shell/pane/tab mapping, Kitty remote inspection, and agent conversation lookup (files + read-only SQLite).
- `apps.rs` — `.desktop` entry loading, app/terminal/web-app matching, Ghostty/Kitty tab restore, Chromium/Firefox safe resume prep.
- `main.rs` — CLI entrypoint implementing all `reynard-session` subcommands.
