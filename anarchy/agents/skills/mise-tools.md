# mise and where tools go

Read this before adding a tool to Anarchy, or before changing how Anarchy uses mise.

## Where a tool goes

The system image is read-only, so a tool is either part of the image or installed for the user. Pick by who needs it:

- A tool every user gets is part of the image: a Fedora or Mink package, or one built in `ferret-linux/packages`, added to `images/build_files/packages.sh` at the repository root. `anarchy update` updates it with the image, so the package turns off the tool's own updater (the mise RPM's `self-update` points at `bootc upgrade`).
- Anything optional is an entry in `default/anarchy/software.json`, installed and removed by `anarchy-software` for the user who asks. The entry's `manager` picks the route, in this preference order: `mise` whenever it carries a decent package (runtimes and most tools; it ships in the base image), then `brew` where mise has nothing decent (currently vim and symfony-cli; the php installer likewise brews php+composer), then an `installer` script under `default/anarchy/installers/` — a mise-based setup script where the app needs more than a binary (a daemon unit, a theme), or the vendor's own installer/curl where neither mise nor brew carries it. Desktop apps go by `flatpak`.
- A coding agent is an `installer` entry handled by `default/anarchy/installers/ai-cli-common.sh`, which maps the agent's command to its source: an npm package through mise (`mise use --global npm:<package>`), a Homebrew formula, or the vendor's own installer. Add a new agent there and in `software.json`, under `install.ai.cli` and `remove.ai.cli` in the menu, in `anarchy-default-agent`, and in `anarchy-agent`.

mise writes only to the user's global config (`mise use --global`), so every tool it installs is the user's own. Anarchy ships no mise tool declarations, lazy tools or auto-install stubs, and doesn't split a kind of tool between mise and another route.

## What Anarchy still asks of mise

- `etc/mise/conf.d/anarchy.toml` holds settings, such as keeping the version a running process uses when `mise up` upgrades it.
- `anarchy update` runs `anarchy-update-mise` for the runtimes the user set up.

Account switching for `claude`, `codex` and `grok` is Anarchy's own, not mise's: `anarchy-agent-account-dispatch` symlinks a dispatcher into `~/.local/state/anarchy/agent-accounts/bin` for each of them that is installed, pointing at `anarchy-agent-account-exec` (which derives the provider from the name it was called by), and `default/shell/common/env-bootstrap` puts that directory first on PATH, so every session, script and editor runs as the selected subscription account. There is no dispatcher for a CLI that isn't installed: installing or removing an agent through Anarchy, switching the dev link, and every `anarchy update` rewrite them, and one whose CLI was removed some other way takes itself away the next time it runs.

## Leave the user's config alone

`~/.config/mise/config.toml` is the user's. Anarchy writes to it only when the user installs a runtime or agent through `anarchy software` or the menu's Install section.
