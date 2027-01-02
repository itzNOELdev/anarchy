# Development Tools

Reynard is made for programming. This chapter covers the editors, language environments, Docker, and Git tools that are either installed already or one pick away in the Reynard menu.

## Editors

Reynard leaves the choice of editor to you, so none is preinstalled. [Neovim](30-neovim.md) comes with a complete setup of ours once you install it. Open the Reynard menu (`Super + Space`) and pick from _Install > Editor_: Neovim, VSCode, VSCodium, Grok Build, RSCode, Zed, Sublime Text, Helix, Vim, and Emacs. Grok Build and RSCode (VS Code rebuilt in Rust, with extensions from Open VSX) come from [FlatPark](https://flatpark.org/) and are marked experimental.

For additional CLI tools not preinstalled or listed in _Install_, use [Homebrew](https://brew.sh/) (`brew install <formula>`), [Mise](https://mise.jdx.dev/), or Flatpak. See [installing and removing software](17-other-packages.md).

The original `vi` editor is also available out of the box. Run `vi filename` to edit a file in the terminal.

Theme matching is offered for `VSCode`, `Grok Build`, `RSCode`, `VSCodium`, `Zed`, `Sublime Text`, `Helix`, `Vim`, and `Emacs`. Vim and Emacs use the theme when they have no config of their own; with one, add `colorscheme reynard` to your vimrc, or `(add-to-list 'custom-theme-load-path "~/.local/state/reynard/current/theme/")` and `(load-theme 'reynard t)` to your Emacs init file.

VSCode, VSCodium, Grok Build, RSCode, Sublime Text, and Emacs are Flatpaks, which normally can't see what is installed on your system. When you install them from the menu, Reynard gives them your commands, including the ones from Mise and Homebrew, your SSH agent, and, in VSCode, VSCodium, Grok Build, and RSCode, a terminal running your own shell. New commands show up in them within seconds. Zed does this by itself.

You can set the system-wide default editor under _Setup > Default Apps_.

## Environment

Reynard supports setting up a whole host of development environments through the _Install > Development_ section of the Reynard menu (`Super + Space`). You'll of course find _Ruby on Rails_, but also all three major runtimes for JavaScript (Node.js, Bun, Deno), as well as popular PHP frameworks like Laravel and Symfony. Oh, and there's Go, Rust, Python, Java, Elixir (with Phoenix), .NET, OCaml, Zig, Clojure, and Scala too. It's a very broad selection!

The majority of these environments are managed by [Mise](https://mise.jdx.dev/). It's a tool that lets you install and run multiple versions of a programming language on the same machine. It's like rbenv or rvm for Ruby or virtualenv for Python, but it works for a bunch of different environments.

To install, say, Ruby yourself, you'd run `mise use -g ruby`, which will both install Ruby and set it as the global default. Or, if your project has a `.ruby-version` file, you can just run `mise i` in the root of that project.

Mise only manages the runtimes you set up from _Install > Development_ or with `mise use` yourself; Reynard installs nothing through it on its own. `reynard update` updates them with the rest of Reynard, and the `mup` alias updates Mise-managed tools only.

An environment comes ready to work in, not just as the bare runtime:

- **Node.js** includes `pnpm`, set up to install commands globally (`pnpm add -g`) into `~/.local/bin`.
- **Python** includes `uv`, for projects, virtual environments and packages.
- **Rust** includes `cargo`, `clippy`, `rustfmt` and `rust-analyzer`, and **Zig** its language server.
- **Go** includes `golangci-lint` for checking code, and `gopls`, its language server.
- **Java** includes Maven and Gradle, for building projects.
- **Elixir** includes Hex and Rebar, for fetching and building dependencies. It comes from Homebrew, as Mise has no build of Erlang for Fedora.
- **OCaml** is set up through [opam](https://opam.ocaml.org/), its package manager. The compiler is built during the install.
- **Clojure** and **Scala** bring Java with them, and Scala includes `sbt` and `scala-cli`.

## Preinstalled CLI tools

Node.js and `playwright-cli` (for agents to drive a browser) come installed as packages, and `reynard update` keeps them current with the rest of the system. [Hunk](https://github.com/modem-dev/hunk), the GitHub and Cloudflare CLIs, a set of linters and a set of git tools are a pick away under _Install > CLI_, and [coding agents](32-ai.md) under _Install > AI > CLI_.

## Docker

[Docker](https://www.docker.com/) hardly needs any introduction. It allows you to run isolated containers, and the developer edition (`dx`) comes with it and [Docker Compose](https://docs.docker.com/compose/). Switch to it under _Update > Edition_.

`docker` runs rootless: your user has its own Docker daemon, so `docker ps` and `docker compose up` need no `sudo` and no password. For a terminal interface, _Install > CLI_ has Lazydocker, which opens on it with `Super + Shift + D`, and Podman TUI for Podman containers.

The system-wide Docker daemon, which runs as root, is separate, with its own containers and images. Reach it with `sudo`: `sudo docker ps`. By default your user is *not* in the `docker` group, as that group is effectively passwordless root: anything in it can `docker run -v /:/host` and take over the machine, so a single rogue script or dependency running as you would otherwise be one command away from root.

If you want to use the system-wide daemon without `sudo` and understand the tradeoff, turn on _Docker without sudo_ in Settings, under _Login & Security_ (or run `reynard security sudoless docker`), which adds you to the `docker` group after a warning. Then `docker --context default` reaches it without `sudo`. After a reboot, `Super + Shift + D` opens Lazydocker on it too, instead of on your rootless one.

You can set up the common databases for local development in Docker using _Install > Development > Docker DB_ in the Reynard menu. Removing them keeps your databases, so they are back when you install the same one again, and offers to delete them.

## GitHub CLI

[GitHub CLI](https://cli.github.com/) is `gh`, for working with repositories, issues, and pull requests from the terminal. _Sign In_ in Settings, under _Login & Security_, installs it and signs you in to GitHub: it opens GitHub's new token page with your computer's name and the right scopes filled in, so you only generate the token and paste it back. Or install it from _Install > CLI > GitHub_, which brings along `act` (runs GitHub Actions on your computer, in Podman or Docker), `actionlint` and `zizmor` (check workflows for mistakes and security holes). Then `gh repo clone org/repo` clones a repository; run `gh --help` to explore its commands.

[Lazygit](29-tuis.md#lazygit), for working with Git itself, is under _Install > CLI_ too, as is [GitUI](https://github.com/gitui-org/gitui), a similar alternative.
