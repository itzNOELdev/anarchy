# mise and where tools go

Read this before adding a tool to Anarchy, or before changing how Anarchy uses mise.

## Where a tool goes

The system image is read-only, so a tool is either part of the image or installed for the user. Pick by who needs it:

- A tool every user gets is part of the image: a Fedora or Mink package, or one built in `ferret-linux/packages`, added to `images/build_files/packages.sh` at the repository root. `anarchy update` updates it with the image, so the package turns off the tool's own updater (the mise RPM's `self-update` points at `bootc upgrade`).
- Anything optional is an entry in `default/anarchy/software.json`, installed and removed by `anarchy-software` for the user who asks. The entry's `manager` picks the route, in this preference order: `mise` whenever it carries a decent package (runtimes and most tools; it ships in the base image), then `brew` where mise has nothing decent (currently elixir, as mise has no Erlang build for Fedora; the php installer likewise brews php+composer, as mise can only compile PHP from source), then an `installer` script under `default/anarchy/installers/`, for an app that needs real work around the install (a daemon unit, a launcher, Rails on top of Ruby) or that only its vendor's own installer carries. A script that would only call mise is a `mise` entry instead. Desktop apps go by `flatpak`, from Flathub, or from FlatPark with `"remote": "flatpark"` when Flathub lacks the app; those are marked `"experimental": true` in the Install menu.
- A coding agent is a `mise` entry with `"agent": true`, which has `anarchy-software` count a copy anywhere on PATH as installed, refuse a CPU the agent can't run on, and set up account switching and the Herdr integration. Use mise's registry name or the vendor's own npm package, checking who publishes it: `kimi-code` on npm, for one, is someone else's program. Only Devin, which has neither, is an `installer` entry. Add a new agent in `software.json`, under `install.ai.cli` and `remove.ai.cli` in the menu, in `anarchy-default-agent`, and in `anarchy-agent`.

A `mise` entry whose vendor only publishes versions mise counts as prereleases needs that option in its ref (`amp[prerelease=true]@latest`), or mise finds no version at all.

A `mise` entry can also carry:

- a list as its `ref`, when several tools make up the entry (Zig and its language server). It is installed when all of them are, and removing it removes them all. They install in the order listed.
- `requires`, tools to install first that stay when the entry is removed (Java for Scala, or Node for Kimi Code, whose npm package crashes on Fedora's Node).

Any entry can carry `setup`, a command and its arguments to run once it is installed (`["anarchy-theme-set-helix"]`).

mise writes only to the user's global config (`mise use --global`), so every tool it installs is the user's own. Anarchy ships no mise tool declarations, lazy tools or auto-install stubs, and doesn't split a kind of tool between mise and another route.

## What Anarchy still asks of mise

- `etc/mise/conf.d/anarchy.toml` holds settings, such as keeping the version a running process uses when `mise up` upgrades it.
- `anarchy update` runs `anarchy-update-mise` for the runtimes the user set up.

Account switching for `claude`, `codex` and `grok` is Anarchy's own, not mise's: `anarchy-agent-account-dispatch` symlinks a dispatcher into `~/.local/state/anarchy/agent-accounts/bin` for each of them that is installed, pointing at `anarchy-agent-account-exec` (which derives the provider from the name it was called by), and `default/shell/common/env-bootstrap` puts that directory first on PATH, so every session, script and editor runs as the selected subscription account. There is no dispatcher for a CLI that isn't installed: installing or removing an agent through Anarchy, switching the dev link, and every `anarchy update` rewrite them, and one whose CLI was removed some other way takes itself away the next time it runs.

## Leave the user's config alone

`~/.config/mise/config.toml` is the user's. Anarchy writes to it only when the user installs a runtime or agent through `anarchy software` or the menu's Install section.
