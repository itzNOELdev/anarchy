# Neovim

[Neovim](https://neovim.io/) is a keyboard-driven text editor that runs in the terminal. Install it from _Install > Editor > Neovim_ in the Reynard menu, and it opens with a complete setup that's been lovingly tuned to showcase the best of what's possible out of the box. Without you having to write a single line of configuration! It's built on [LazyVim](https://www.lazyvim.org/), a distribution of Neovim plugins and configurations. It's awesome.

Neovim is a modern implementation of [the vi editor](<https://en.wikipedia.org/wiki/Vi_(text_editor)>) created by Bill Joy all the way back in 1976. It's a modal editor where insert mode and command mode are separated, and it's a bit of a superpower once you learn even just a subset of the incredibly deep key command set. But it's also quite the learning curve!

## Starting Neovim

It's usually easiest to drive Neovim from the terminal by navigating to the directory you wish to work in and typing `n`. The `n` is the alias for `nvim`, which will open the present directory by default. You can open a single file with `n myfile.txt`.

`Super + Shift + N` launches your default editor. Until you have one, it offers to install one. With several installed, pick the default under _Setup > Default Apps_.

Typing `n` without Neovim installs it first. The setup comes with Reynard, so only Neovim itself is downloaded, and after that it works offline. Commands that wait for an editor, such as `git commit`, open `vi` as long as you have no other.

## Keeping it up to date

Neovim itself updates with `reynard update`. So does Reynard's setup, its plugins included, as long as you haven't changed it: the first launch after an update puts the new version in place.

Once you edit anything in `~/.config/nvim`, or update the plugins yourself with `:Lazy`, the setup is yours and Reynard leaves it alone. To go back to Reynard's, run `reynard-nvim-setup --refresh`; it keeps your config as `~/.config/nvim.backup`.

## Learning vim

If you're totally new to vim-style editing, check out [ThePrimeagen's Vim As Your Editor series](https://www.youtube.com/watch?v=X6AR2RMB5tE&list=PLm323Lc7iSW_wuxqmKx_xxNtJC_hJbQ7R) on YouTube. That'll teach you the basics. Just know that unlike more familiar mainstream editors, it's going to take you longer to get basic proficiency with vim. But once you do, the payoff is also larger.

Neovim is basically infinitely configurable. If you really want to go nuts, you can create your own Neovim configuration from scratch. There's a great course from [Typecraft on setting up Neovim from scratch](https://www.youtube.com/watch?v=zHTeCSVAFNY). And [ThePrimeagen has one as well](https://www.youtube.com/watch?v=w7i4amO_zaE).

## LazyVim Basics

This short introduction won't teach you vim, but it shows a few basics of LazyVim and how to get around.

First, Neovim has the idea of the leader key. That's basically the gateway to all the commands. LazyVim has set that to `Space`. So just press that, wait a second, and you'll see a bunch of options explained inline.

Here are some basic commands worth knowing:

- `Space Space` - Fuzzy-find any file in the current directory.
- `Space S G` - Search all files using grep with a preview.
- `Space E` - Toggle the file tree on/off.
- `Ctrl + W W` - Hop from the file tree to the editor and back.
- `Shift + H` - Move left between the open tabs (vim calls them buffers).
- `Shift + L` - Move right between the open tabs.
- `Space B D` - Close a tab.
- `Space B O` - Close all other tabs but the current.
- `Space G G` - Launch LazyGit in a floating pane from the current directory.
- `Space U W` - Toggle soft wrap.

While you're in the file tree (`Space E` to reveal, `Ctrl + W W` to hop over there), you can add a new file with `a` or a new directory with `A`. Press `?` while in the tree to see all commands.

You can see all the possible commands on [the LazyVim Keymaps page](https://www.lazyvim.org/keymaps), and the ones above are in the [hotkeys](10-hotkeys.md#neovim-w-lazyvim) reference too.

## Using Neovim for sudo edits

If you need to edit files that you can only change as the administrator (root), run `sudoedit /etc/sudoers.d/00-sudo-only-file`. It opens your default editor, so set Neovim under _Setup > Default Apps_ if you want it there with all your plugins.
