# Configuration surfaces and home writes

How each piece of configuration Omarchy ships reaches a user on Anarchy, and what happens to everything Omarchy wrote into home directories. Mechanisms are the spec's ladder: **native** (the app's own system or include support), **launcher** (a launcher or session option pointing at the image's file), **link** (link to the image's file only when the user has nothing at that path), **sync** (a recorded, conflict-aware copy for apps that rewrite their own file). "Verify" means Task 8, 9 or 12 confirms the lookup with the packaged version before relying on it.

Omarchy put user config in place three ways (`docs/file-layout.md`): `/etc/skel` at account creation, `omarchy-provision-user` plus `install/user/*.sh` once per user, and `omarchy-reinstall-configs` on request. Anarchy uses none of them.

## `config/` (was `/etc/skel/.config`)

| Entry | Reader and lookup | Anarchy mechanism | Owner task |
| --- | --- | --- | --- |
| `hypr/hyprland.lua` | Hyprland reads `$XDG_CONFIG_HOME/hypr/hyprland.lua`, or `--config <file>` | launcher: `start-hyprland` passes the user's file if present, else the image entry point; user modules load through `require_optional` | 8 |
| `hypr/early.lua`, `monitors.lua`, `input.lua`, `bindings.lua`, `looknfeel.lua`, `autostart.lua` | Loaded by the image entry point when present | Early switches load before the defaults. Other modules load after them. `anarchy config edit` creates an override from the shipped example. | 8 |
| `hypr/.luarc.json` | Lua language server in the user's editor | Example only | 8 |
| `hypr/hyprsunset.conf` | Hyprutils searches the user's config followed by the XDG system directories | native: `/etc/xdg/hypr/hyprsunset.conf` | 8 |
| `hypr/xdph.conf` | xdg-desktop-portal-hyprland reads `$XDG_CONFIG_HOME/hypr/xdph.conf` | launcher: the portal uses the image config directory when the user has no `xdph.conf`. The share picker uses the user's original config directory. | 8 |
| `ghostty/config` | Ghostty reads `$XDG_CONFIG_HOME/ghostty/config` and `config.ghostty`; `--config-default-files=false` and `--config-file=?<path>` (optional) exist | launcher: `ghostty --config-default-files=false --config-file=<image config> --config-file=?<user config> --config-file=?<user config.ghostty>`; also used by the `.desktop` file and D-Bus activation (verify order with a real launch and reload) | 12 |
| `alacritty/alacritty.toml` | Alacritty falls back to `/etc/alacritty/alacritty.toml`; a user file replaces it and can `import` the image's | native: install to `/etc/alacritty/alacritty.toml` | 8 |
| `kitty/kitty.conf` | kitty reads `$XDG_CONFIG_DIRS/kitty/kitty.conf`; Omarchy already ships `etc/xdg/kitty/kitty.conf` | native: `/etc/xdg/kitty/kitty.conf`; drop the skel copy | 8 |
| `foot/foot.ini` | foot falls back to `$XDG_CONFIG_DIRS/foot/foot.ini` | native: `/etc/xdg/foot/foot.ini` | 8 |
| `btop/btop.conf` | btop reads and rewrites `$XDG_CONFIG_HOME/btop/btop.conf` on exit | btop owns its config. The shipped config stays an example. Linking a rendered theme belongs to the theme activation in Task 10. | 8 |
| `git/config` | git reads `/etc/gitconfig`, then the user's | native: append an include to `/etc/gitconfig` so Mink's Git LFS filter stays in place | 8 |
| `lazygit/config.yml` | Lazygit checks the user and system XDG directories. Paths set in `LG_CONFIG_FILE` must exist. | native: `/etc/xdg/lazygit/config.yml`; user config replaces the empty image example | 8 |
| `tmux/tmux.conf` | tmux reads `/etc/tmux.conf`, then the user's | native: `/etc/tmux.conf` | 8 |
| `starship.toml` | starship reads `STARSHIP_CONFIG`, else `$XDG_CONFIG_HOME/starship.toml` | Bash and zsh set `STARSHIP_CONFIG` to the image file when no explicit config or user `starship.toml` exists | 9 |
| `fcitx5/config`, `fcitx5/conf/*.conf` | fcitx5 reads its config dirs including `$XDG_CONFIG_DIRS/fcitx5` and rewrites the user copy | native: `/etc/xdg/fcitx5/`; user changes written by fcitx5 itself | 8 |
| `wireplumber/wireplumber.conf.d/*.conf` | WirePlumber reads `/usr/share/wireplumber/wireplumber.conf.d` and `/etc/wireplumber/...` | native: `/usr/share/wireplumber/wireplumber.conf.d/` | 8 |
| `xdg-desktop-portal/hyprland-portals.conf` | xdg-desktop-portal reads `/usr/share/xdg-desktop-portal/` and `/etc/xdg-desktop-portal/` | native: `/usr/share/xdg-desktop-portal/hyprland-portals.conf`; the FileChooser entry points at stash's portal backend | 7 |
| `hyprland-mimeapps.list` | XDG MIME reads desktop-specific lists in `$XDG_CONFIG_DIRS` | native: `/etc/xdg/hyprland-mimeapps.list`; the user's own list wins | 12 |
| `lure/config.yaml` | lure reads `$XDG_CONFIG_HOME/lure/config.yaml`, or the file `--config` names | the launcher passes the image's `config/lure/config.yaml` when the user has none | 7 |
| `autostart/org.fcitx.Fcitx5.desktop`, `print-applet.desktop` | XDG autostart reads `/etc/xdg/autostart` | native: `/etc/xdg/autostart/` | 8 |
| `autostart/limine-snapper-notify.desktop` | Limine/Snapper | drop (Task 2 group D) | 2 |
| `chrome-flags.conf`, `chromium-flags.conf` | Arch's Chrome and Chromium launchers read these user files | replace with Helium launcher flags and policy | 12 |
| `chromium/Default/Preferences` | Seeded Chromium profile | dropped: browser profiles are not seeded or edited; Helium gets its launcher flags from the image desktop override and policy from `/etc/chromium/policies/managed/` | 12 |
| `opencode/opencode.json`, `cli.json` | OpenCode reads the user config and merges a file named by `OPENCODE_CONFIG` (verify) | launcher: session sets `OPENCODE_CONFIG` to the image file | 13 |
| `herdr/config.toml` | herdr reads the user path (verify) | link | 13 |
| `qtengine/config.json` | QtEngine reads the user's file and searches `$XDG_CONFIG_DIRS` when absent | native: `/etc/xdg/qtengine/config.json` | 8 |
| `anarchy/shell.json` | The shell, bar and dock read `$XDG_CONFIG_HOME/anarchy/shell.json` | readers fall back to the image's `config/anarchy/shell.json`; user file written only by user actions | 8 |
| `omarchy/hooks/**/*.sample`, `omarchy/themed/*.sample`, `omarchy/extensions/omarchy-menu.jsonc`, `omarchy/defaults/dictation` | Examples the user copies or enables | Ship as examples under `/usr/share/anarchy/config/anarchy/`; nothing in home | 8 |
| `cliamp/config.toml`, `obsidian/user-flags.conf` | Bundled apps | drop (Task 2 group G) | 2 |

## Other `/etc/skel` content

| Entry | Anarchy |
| --- | --- |
| `default/bashrc` → `~/.bashrc` | Bash loads the environment from `/etc/profile.d/anarchy.sh` and interactive setup from `/etc/profile.d/zz-anarchy.sh` after Fedora's system aliases. Non-login Bash uses the existing `~/.bashrc` source of `/etc/bashrc`. zsh loads `/etc/zsh-ferret-overrides` before Mink initializes completion and the prompt. |
| `applications/*.desktop` → `~/.local/share/applications/` | Anarchy-owned launchers go to `/usr/share/applications/`; web apps are dropped |
| `default/hypr/toggles/*.lua` → `~/.local/state/omarchy/toggles/hypr/` | Toggles are state: absent means off; the toggle command creates them |
| `default/nautilus-python/extensions/*.py` | Dropped with Nautilus (stash is the file manager) unless Task 12 keeps Nautilus |
| `config/omarchy/branding/{about,screensaver}.txt` | Read from the image; a user file overrides |
| `.local/state/omarchy/migrations/*` | Dropped with the migration system |

## Per-user setup (`omarchy-provision-user`, `install/user/*.sh`, first-run)

| Step | What it wrote | Anarchy |
| --- | --- | --- |
| `theme.sh` | Default theme selection, fcitx5/Qt/pi theme activation, btop link | `anarchy-theme-ensure` on login (Task 10), without recording a selection |
| `chromium.sh` | Chromium extensions and title-bar prefs | Helium policy (Task 12) |
| `xcompose.sh` | `~/.XCompose` with the user's name and email | `XCOMPOSEFILE` uses the image default until the user creates a personal file or selects a different Compose path. |
| `language.sh`, `region.sh`, `input-method.sh` | Language, region files copied into home | Language and region read from system locale on first login; user changes are user actions |
| `mise-work.sh` | `~/Work`, `~/Work/tries` | Drop; created when a tool needs it |
| `default-keyring.sh` | Passwordless gnome-keyring keyring | Password logins use oo7 via Fedora's greetd PAM stack. On explicit greetd autologin, GNOME Keyring opens the passwordless default collection. Anarchy provisions that collection only when the user's keyring directory has no collection or default alias. Existing encrypted collections keep their original password and may still prompt after switching to autologin. |
| `platform-setup.sh` | Platform hook | Drop (Task 2 group E) |
| `hardware/asus/fix-audio-mixer.sh` | User WirePlumber drop-in on ASUS ROG | System WirePlumber drop-in gated on the hardware (Task 8) |
| `hardware/asus/fix-mic.sh`, `framework/fix-f13-amd-audio-input.sh` | Mixer and card profile set per user | Keep as login-time hardware steps or system defaults (Task 8) |
| `hardware/dell/xps13-text-scaling.sh` | Text size | Keep as hardware default |
| `hardware/vm-no-animations.sh` | Toggle copied into state | Decide at login from `anarchy-hw-vm`, no file written |
| `hardware/qualcomm/*`, `fix-nouveau-cursor.sh` | ARM camera/video, nouveau | Drop (ARM) / NVIDIA image only if still needed (Task 11) |
| xdg-user-dirs, GTK bookmarks, default browser and mailto (provision-user) | Standard dirs, bookmarks, MIME | xdg-user-dirs runs on login as Fedora does; MIME defaults from the image (Task 12) |
| first-run `gnome-theme.sh`, `gtk-primary-paste.sh`, `gtk-window-buttons.sh` | `gsettings` per user | System dconf defaults (`/etc/dconf/db/local.d/`) |
| first-run `enable-user-units.sh` | Enables user units | `systemctl --global enable` and presets in the image |
| first-run `welcome.sh`, `wifi.sh`, `setup-agent.hook`, `setup-fingerprint.hook` | Notifications and invitations | Keep as first-login prompts; they write only when the user acts |
| first-run `ssh-agent.sh`, `superwhisper.sh` | Agent and dictation setup | ssh agent comes from gcr; dictation setup runs when dictation is installed |
| first-run `audio-tuning.sh`, `camera-tuning.sh` | Hardware tuning toggles | Keep where the hardware is x86 and supported (Task 8) |
| first-run `disk-recovery-key.sh` | Shows the LUKS recovery key from the installer | Drop (installer) |

## User-action writes (kept)

Commands the user runs on purpose keep writing to home as they do today: theme set, font set, toggles, keybinding and monitor edits from the menu, dock and bar changes, agent account setup, security setup (SSH keys, fingerprint, FIDO2), dictation and AI tool setup, hooks. These are the user's settings and survive every image update.

## `etc/` (system files)

Installed by the image build. Where the software has a vendor directory under `/usr/lib` or `/usr/share`, the file goes there so an administrator can still override it in `/etc`.

| Files | Destination | Notes |
| --- | --- | --- |
| `sysctl.d/*`, `tmpfiles.d/*` (kept ones), `udev/rules.d/*`, `modprobe.d/*`, `sysusers.d/*` | `/usr/lib/<dir>/` | Check overlap with Mink's `70-ferret.conf`, `thp.conf`, `coredump.conf` (inventory) |
| `systemd/*.conf.d/*`, `systemd/system/**`, `systemd/user/**` | `/usr/lib/systemd/...` | Plymouth replacement units (`plymouth-*.service`, `omarchy-shutdown-splash`, `omarchy-splash-hold`, `omarchy-shutdown-ramfs.timer`, shutdown-splash drop-ins) wait for Task 17; Docker and Snapper drop-ins dropped |
| `NetworkManager/conf.d/*`, `dispatcher.d/*` | `/usr/lib/NetworkManager/conf.d/`, `/usr/lib/NetworkManager/dispatcher.d/` | |
| `pipewire/*.conf.d/*`, `wireplumber/*` | `/usr/share/pipewire/...`, `/usr/share/wireplumber/...` | `50-cix-sky1-audio.conf` is ARM: drop |
| `pam.d/greetd-greeter`, `pam.d/omarchy-login`, `security/faillock.conf` | `/etc/pam.d/`, `/etc/security/` | Fixed paths; reviewed with oo7 in Task 7 |
| `sudoers.d/*` | `/etc/sudoers.d/` | Fixed path; command names renamed in Task 3 |
| `profile.d/omarchy.sh` | `/etc/profile.d/anarchy.sh` | Task 9 |
| `mise/conf.d/*` | `/etc/mise/conf.d/` | Mise's system config path |
| `xdg/kitty/kitty.conf` | `/etc/xdg/kitty/` | |
| `xkb/rules/evdev`, `xkb/symbols/omarchy` | `/usr/share/X11/xkb/` additions or `/etc/xkb/` (verify which libxkbcommon reads) | |
| `plymouth/plymouthd.conf` | Not installed: the Containerfile sets the theme | |
| `fastfetch/config.jsonc`, `gnupg/dirmngr.conf`, `cups/*`, `intel_lpmd/*` | `/etc/...` | Only if the program is in the image (inventory) |
| `initcpio/*`, `mkinitcpio.conf.d/*`, `limine-entry-tool.d/*`, `nsswitch.conf`, `docker/daemon.json`, `systemd/system/ufw.service`, `tmpfiles.d/linux-modules-cleanup.conf`, `systemd/system/snapper-cleanup.service.d` | Not installed | Removed in Task 2 (splash hook kept for Task 17) |
