# Forage

Forage manages optional software for Reynard. The desktop and terminal use `reynard-software` and `reynard-software-progress`, which keep the command metadata and pass their arguments to Forage.

- `forage software <list|status|installed|detect|install|remove|data|delete-data> ...` reads the software catalog and image manifest. Flatpak, mise, Homebrew and individual installers handle the actual changes.
- `forage progress [--foreground] [--quiet] [--terminal] <install|remove|delete-data> <id> [name]` queues a job, follows its output through a pseudo-terminal and updates a single notification. Failed jobs keep their logs under `$XDG_STATE_HOME/reynard/installs` or `~/.local/state/reynard/installs`.

Removal keeps user data. A separate delete-data request checks installation status again before deleting anything. Privileged installer steps still go through `reynard-software-root`.

Run `cargo test --locked` and `cargo build --release --locked` here. On Reynard, put the release binary on PATH and run `bash test/shell.d/software-test.sh` and `bash test/shell.d/software-progress-test.sh` from the desktop checkout.
