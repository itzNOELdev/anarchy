# mise and where tools go

Read this before adding a tool to Anarchy, or before changing how Anarchy uses mise.

## Anarchy declares no mise tools

mise manages the language runtimes a user sets up from _Install > Development_ (`anarchy-install-dev-env`), each one written to the user's own config with `mise use --global`. Anarchy installs nothing through mise on its own, and ships no tool declarations, lazy tools or auto-install stubs.

Every other tool is a package in omacom/omarchy-pkgs, updated by `anarchy update` like the rest of the system:

- A tool everyone gets goes in `install/anarchy-base.packages` (`uv`, `nodejs`, `playwright-cli`).
- A coding agent is a package on the fast ring, which publishes each upstream release to every channel within the hour. It is installed explicitly, from _Install > AI > CLI_ or by picking it in the agents panel, through `anarchy-install-ai-cli`, which maps the agent's command to its package. Add a new agent there, under `install.ai.cli` and `remove.ai.cli` in the menu, in `anarchy-default-agent`, and in `anarchy-agent`.
- Any other optional CLI goes under _Install > CLI_ and _Remove > CLI_ (GitHub, Hunk, Basecamp, Cloudflare, HEY); gh also comes with _Setup > Git_.
- A package turns off the tool's own updater, since pacman owns updates.

Don't split a kind of tool between mise and packages, and don't add a mise declaration to get a tool installed.

## What Anarchy still asks of mise

- `etc/mise/conf.d/anarchy.toml` holds settings, such as keeping the version a running process uses when `mise up` upgrades it.
- `anarchy update` runs `anarchy-update-mise` for the runtimes the user set up.

Account switching for `claude`, `codex` and `grok` is Anarchy's own, not mise's: `anarchy-agent-account-dispatch` writes a dispatcher into `~/.local/state/anarchy/agent-accounts/bin` for each of them that is installed, running `anarchy-agent-account-exec`, and `default/shell/common/env-bootstrap` puts that directory first on PATH, so every session, script and editor runs as the selected subscription account. There is no dispatcher for a CLI that isn't installed: installing or removing an agent through Anarchy rewrites them, and one whose CLI was removed some other way takes itself away the next time it runs.

## Leave the user's config alone

`~/.config/mise/config.toml` is the user's. Anarchy writes to it only when the user asks for a runtime from _Install > Development_, and a migration may hand a tool Anarchy no longer ships to it, so the tool keeps working as the user's own.
