# nvim

Reynard's Neovim setup: LazyVim with Reynard's options, transparency, one colorscheme drawn from every theme, and live theme switching. `reynard-linux/packages` builds it into the `reynard-nvim` RPM: the [LazyVim starter](https://github.com/LazyVim/starter) with `config/` laid over it, its plugins fetched at build time, all under `/usr/share/reynard-nvim`.

A user with no Neovim config of their own gets a copy on their first launch: `sysinit.vim`, installed as `/etc/xdg/nvim/sysinit.vim`, runs `bin/reynard-nvim-setup`, which copies the config to `~/.config/nvim` and the plugins to `~/.local/share/nvim`, and links `lua/plugins/theme.lua` to the current theme's `neovim.lua`. While that copy is unedited, the first launch after a system update replaces it with the image's newer one (`reynard-nvim-setup --update`), offline. Once anything in it differs, plugins updated with `:Lazy` included, it is the user's own and stays as it is. `reynard-nvim-setup --refresh` goes back to Reynard's setup, keeping an edited config as `~/.config/nvim.backup`.

Neovim itself isn't a dependency: it is an optional app (`reynard software install nvim`), which Reynard installs when it is first launched.

| Path | What it holds |
| --- | --- |
| `config/` | Files laid over the LazyVim starter |
| `bin/reynard-nvim-setup` | Copies the setup into the current user's home |
| `sysinit.vim` | Runs the setup on a first launch and after an update |

## License

GPL-3.0, in [LICENSE](LICENSE). The notices of the work it builds on are in [NOTICE](NOTICE).
