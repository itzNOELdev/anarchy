# Install and Remove routes

Every Install and Remove option in Omarchy's menu, and the route Anarchy uses for it. `anarchy software` has four install routes: **Flatpak** (Flathub app ID, user scope by default), **Mise** (including its `npm:`, `pipx:` and `cargo:` backends), **Brew**, and **Installer** (a script under `default/anarchy/installers/`, run as the user). **Image** means the app ships in the base image: it can be selected as a default but has no install or remove route. **No route** means Anarchy does not offer it. Otter and Podman are not install routes: Podman appears only inside an Installer script that starts containers. Flathub IDs were checked against Flathub's catalogue on 2026-12-11. Entries marked *verify* still need checking against the upstream's current instructions; a failed check moves the entry to "No route" for the project owner to review.

## AI

| Option | Today (Arch) | Route |
| --- | --- | --- |
| Claude Code CLI | `claude-code` | Mise `claude@latest` |
| Codex CLI | `openai-codex` | Mise `codex@latest` |
| OpenCode CLI | `opencode` | Mise `opencode@latest` |
| GitHub Copilot CLI | `github-copilot-cli` | Mise `copilot@latest` |
| Crush | `crush-bin` | Mise `crush@latest` |
| Cursor Agent | `cursor-cli` | Mise `cursor-agent@latest` |
| Amp CLI | `amp-cli` | Mise `amp@latest` |
| Qwen Code | `qwen-code` | Mise `qwen-code@latest` |
| Kilo Code CLI | `kilocode-cli` | Mise `npm:@kilocode/cli` |
| Kimi Code | `kimi-code` | Mise `npm:@moonshot-ai/kimi-code`, with Mise's Node |
| Grok CLI, Antigravity CLI (agy), Muse, Oh My Pi (omp), OpenRouter Ori, DeepSeek dsh, MiniMax Code, Freebuff, Devin CLI | Omarchy/AUR packages | Mise; Devin by Installer: `ai-devin.sh` *verify* |
| ChatGPT/Codex desktop, Claude desktop, Hermes, Herdr, OpenClaw, Amp desktop, Antigravity desktop, OpenCode desktop, Perplexity, Grok Bot | AUR/Omarchy packages, AppImages, installers | Installer (upstream AppImage or script into `~/.local`) *verify*; OpenClaw as Mise `npm:openclaw` |
| LM Studio | `lmstudio-bin` | Installer: official AppImage *verify* |
| Ollama | `ollama` | Installer: `ai-ollama.sh` → Brew `ollama` after `brew-install` |

## Browsers

| Option | Route |
| --- | --- |
| Brave | Flatpak `com.brave.Browser` |
| Brave Origin | Image-only RPM in `ferret-pkgs`: No route *(project owner)* |
| Chrome | Flatpak `com.google.Chrome` |
| Chromium | Flatpak `org.chromium.Chromium` |
| Edge | Flatpak `com.microsoft.Edge` |
| Firefox | Flatpak `org.mozilla.firefox` |
| Zen | Flatpak `app.zen_browser.zen` |
| Ladybird | Flatpak `org.ladybird.Ladybird` from the project's own `flatpak.ladybird.org` |
| Browser extensions, Copy URL, yt-dlp, system title bar, Claude extension, IPU7 camera | Kept as Helium integrations (Task 12); Snapdragon parts dropped |

## Editors and terminals

| Option | Route |
| --- | --- |
| Helix | Mise `helix@latest` |
| Emacs | Flatpak `org.gnu.emacs` (Omarchy's `omarchy-emacs` theme package becomes config shipped in the image) |
| VS Code | Flatpak `com.visualstudio.code` (default, launch, theme and extensions are Flatpak-aware) |
| Zed | Flatpak `dev.zed.Zed` |
| Sublime Text | Flatpak `com.sublimehq.SublimeText` |
| Vim | mise `vim` |
| Ghostty | Image |
| Kitty | Installer: kitty's official installer into `~/.local/kitty.app` |
| Alacritty | No Flatpak or Brew build for Linux; candidates: ship in image, or Mise `cargo:alacritty` (builds from source) *(project owner)* |
| Foot | No Flatpak or Brew build; candidate: ship in image *(project owner)* |

## Development environments

| Option | Route |
| --- | --- |
| Node, Bun, Deno, Go, Java, Python, Ruby, Rust, Zig, Clojure, .NET, Scala, OCaml (through opam) | Mise |
| Elixir (with Erlang) | Brew `elixir` |
| PHP, Laravel, Symfony | Brew `php` and `composer`; Laravel installer through Composer; Symfony CLI from its GitHub release through mise |
| Phoenix | Brew `elixir`, then `mix archive.install hex phx_new` |
| Docker databases | Installer: `dev-dbs.sh` starts the same images and options as Podman containers, with `podman` instead of `docker`, each with its data in a volume that outlives it |

## Fonts

| Option | Route |
| --- | --- |
| Nerd Fonts (Bitstream Vera, Cascadia Mono, Fira Code, Iosevka, Meslo, Victor Mono) | Installer: release archive from `ryanoasis/nerd-fonts` into `~/.local/share/fonts` |
| Maple Mono CN | Installer: upstream release archive into `~/.local/share/fonts` |

## Gaming

| Option | Route |
| --- | --- |
| Steam | Flatpak `com.valvesoftware.Steam` |
| Heroic (and Epic) | Flatpak `com.heroicgameslauncher.hgl` |
| Lutris (and Battle.net through it) | Flatpak `net.lutris.Lutris` |
| RetroArch | Flatpak `org.libretro.RetroArch` |
| Minecraft | Flatpak `com.mojang.Minecraft` |
| Moonlight | Flatpak `com.moonlight_stream.Moonlight` |
| GeForce NOW | Installer: NVIDIA's `GeForceNOWSetup.bin`, which installs a Flatpak from NVIDIA's own remote (what Omarchy already does) |
| Gaming tools (MangoHud, Gamescope, GameMode) | Flatpak extensions for the Flatpak launchers (`org.freedesktop.Platform.VulkanLayer.MangoHud`, `com.valvesoftware.Steam.Utility.gamescope`); GameMode needs the host daemon: No route without the image *(project owner)* |
| 32-bit GPU libraries | Not needed with Flatpak launchers: drop |
| Xbox controllers | Image (Mink ships xpadneo and xone) |
| Xbox Cloud Gaming | Web app (needs the web app installer, see ruling in the ledger) |

## Services and apps

| Option | Route |
| --- | --- |
| 1Password | Flatpak `com.onepassword.OnePassword`; CLI by installer *verify* |
| Bitwarden | Flatpak `com.bitwarden.desktop` |
| Dropbox | Flatpak `com.dropbox.Client` |
| Signal | Flatpak `org.signal.Signal` |
| Slack | Flatpak `com.slack.Slack` |
| WeChat | Flatpak `com.tencent.WeChat` *verify* |
| DingTalk | Flatpak `com.dingtalk.DingTalk` *verify* |
| Notion | No official Linux app; web app *(project owner)* |
| Grok Build (formerly Cursor) | Flatpak `co.anysphere.cursor` from FlatPark |
| VSCodium | Flatpak `com.vscodium.codium` |
| RSCode | Flatpak `com.rokartur.rscode` from FlatPark |
| DaVinci Resolve, Resolve Studio | Flatpak `com.blackmagic.Resolve`, `com.blackmagic.ResolveStudio` from FlatPark; an installer that fetches Resolve from Blackmagic on first launch |
| T3 Code | Flatpak `com.t3tools.t3code` from FlatPark |
| Sunshine | Flatpak `dev.lizardbyte.app.Sunshine` |
| Microsoft 365, Tailscale admin console | Web apps |
| Tailscale | System daemon: No route without layering; candidate: ship in image *(project owner)* |
| NordVPN | System daemon: No route *(project owner)* |
| ONCE | Needs Docker as a system service: No route on the standard image *(project owner)* |
| Basecamp CLI, HEY CLI | Installer or Brew *verify* |
| Flatpak | Image (Mink) |

## Dictation

| Option | Route |
| --- | --- |
| Voxtype | Ships in the base image; no install route |
| Superwhisper | Installer *verify* |

## Dropped (not software installs)

`install-preinstalls`, `remove-preinstalls` (bundled apps), `install-gaming-gpu-lib32`, `install-video-decode` (Snapdragon), `install-app` and `install-and-launch` as generic pacman front ends (replaced by `anarchy software`). The `image`, `otter` and `wip` catalog managers were removed with them: image-owned apps stay selectable as defaults, and Otter has no install route.
