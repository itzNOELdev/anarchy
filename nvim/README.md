# nvim

Anarchy's Neovim setup: LazyVim with Anarchy's options, transparency, colorschemes for every theme, and live theme switching. `ferret-linux/packages` builds it into the `anarchy-nvim` RPM: the [LazyVim starter](https://github.com/LazyVim/starter) with `config/` laid over it, its plugins fetched at build time, all under `/usr/share/anarchy-nvim`.

A user with no Neovim config of their own gets a copy on their first launch: `sysinit.vim`, installed as `/etc/xdg/nvim/sysinit.vim`, runs `bin/anarchy-nvim-setup`, which copies the config to `~/.config/nvim` and the plugins to `~/.local/share/nvim`, and links `lua/plugins/theme.lua` to the current theme's `neovim.lua`. It does this once; the copy is then the user's, updated with `:Lazy`. `anarchy-nvim-setup --refresh` backs up the config and installs both afresh.

| Path | What it holds |
| --- | --- |
| `config/` | Files laid over the LazyVim starter |
| `bin/anarchy-nvim-setup` | Copies the setup into the current user's home |
| `sysinit.vim` | Runs the setup on a first launch, after Fedora's own `sysinit.vim` |

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
