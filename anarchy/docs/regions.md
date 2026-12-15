# Regional defaults

Regions customize defaults independently of the image a machine runs and of its language: which mirrors developer tools download from, which shipped launchers a user gets, and the theme a new user starts with. Country identifiers are lowercase, officially assigned ISO 3166-1 alpha-2 codes. `global` is a reserved value for no country-specific additions. Only implemented profiles are accepted; currently `global` and `cn`.

Every Anarchy image is the same everywhere, and the system's packages come from the image, so a region never changes where packages or images come from.

## Runtime configuration

The machine's region is the plain-text file `/etc/anarchy/region`, owned by root and world-readable (`0644`). A missing file means `global`; an unsupported value is an error. A new machine has none, so it is global until its owner picks an edition under _Setup > Region > Edition_ (`anarchy region set <cn|global>`).

The switch writes the marker, installs or removes the region's `environment.conf` (in effect from the next restart), and adds the region's launchers, then reloads Hyprland for its web app hotkeys and runs `anarchy-update -y`. It never removes a launcher, so switching back to global keeps China's, and it puts back the shipped copy of each launcher the new edition lists. For the calling user it removes the `home/` files another edition seeded while they still match the shipped copy, then seeds the new edition's where nothing is. Neither reaches through a symlink, so a config file the user wrote, edited or keeps in a linked dotfiles folder stays as it is. Comparing with the shipped copy needs no record of what was seeded, at the cost that a copy seeded by a release whose file has since changed counts as edited and stays. Other users keep theirs. A failure part way leaves the switch half-applied and says to rerun it.

## Profile layout

Each profile lives in `default/regions/<code>/`, and `default/regions/global/` holds the world's `applications` and `theme`. Every region has its own `applications` and `theme`, and a new launcher goes on each list that should have it.

- `timezones`: the timezones that belong to this region, one per line, with blank lines and `#` comments allowed. List tzdata's backward-compatible names too. A timezone may belong to at most one profile. Hong Kong, Macau and Taiwan belong to no regional profile under any timezone name: `global` lists them, and a test keeps it that way.
- `applications`: the launchers in `applications/` the region installs, by file name without `.desktop`, one per line, with blank lines and `#` comments allowed. `anarchy-refresh-applications` copies exactly these, and later refreshes never remove a launcher, so a user who adds one back keeps it.
- `environment.conf` (optional): session environment installed to `/etc/environment.d/60-anarchy-region.conf` by `anarchy-region-set`. China's points mise's Node builds (`MISE_NODE_MIRROR_URL`) and every npm package, mise's included (`NPM_CONFIG_REGISTRY`), at Alibaba's npmmirror, Go modules at goproxy.cn (`GOPROXY`), rustup at ByteDance's rsproxy (`RUSTUP_DIST_SERVER`, `RUSTUP_UPDATE_ROOT`), pip and uv at Alibaba's PyPI mirror (`PIP_INDEX_URL`, `UV_DEFAULT_INDEX`), and hex.pm at Upyun's mirror (`HEX_MIRROR`).
- `home/` (optional): config files `anarchy-region-set` seeds into the calling user's home, never replacing a file already there. China's point RubyGems and Bundler (`.gemrc`, `.bundle/config`) and Composer (`.config/composer/config.json`) at Alibaba's mirrors, and Cargo (`.cargo/config.toml`) at ByteDance's rsproxy.
- `theme`: the name of the theme a new user starts with (Tokyo Night in `global`), read by `anarchy-theme-default`. It applies only when the user has no theme yet.

A profile adds mirrors of registries every machine already uses, never a source or a signing key of its own.

## Scope of the China profile

The China profile points developer tools at mirrors that work from China and starts new users on Jade Horse. The menu hides what China blocks: Learn > Community (Discord) and the Signal, Dropbox, NordVPN and Microsoft rows of Install > Service, each shown only where `anarchy-region-global` succeeds. Default Harness and Install > AI do the same for what is tied to services unavailable in China: the harnesses Claude Code, Codex, Grok Build, Amp, Antigravity, Copilot, Cursor, Devin, Kiro, Muse, Freebuff, Command Code and Ori, and the desktop apps Amp, Antigravity, ChatGPT, Claude, Grok Bot and Perplexity. Install > Gaming hides NVIDIA GeForce NOW and Xbox Cloud Gaming, which aren't offered in China, Setup > Network > DNS offers Alibaba's AliDNS (`anarchy-dns AliDNS`) in place of Google's and Cloudflare's resolvers, Install > Service offers DingTalk in place of Slack, Install > Editor leaves out Grok Build, and the Agents panel's add picker offers only MiniMax, Z.ai, and Kimi under subscriptions and DeepSeek under pay as you go. AliDNS and DingTalk show only where `anarchy-region-cn` succeeds. China keeps the harnesses of Chinese AI providers (Kimi, Qwen Code, MiniMax Code, DeepSeek Harness), the open ones that work with any provider's models, and the local and provider-agnostic apps (Herdr, Hermes, LM Studio, Ollama, OpenClaw, T3 Code). `anarchy-region` prints the region, and `anarchy-region-cn` and `anarchy-region-global` succeed on a machine of that region, so guards test a region positively, and code tests the region through them rather than reading `/etc/anarchy/region` itself. Language is a separate choice, not part of a region: a Chinese speaker outside China keeps the global defaults, and a China machine in English still gets the regional ones.

## Remaining release validation

Unit tests cover the timezone lists and the switch. They do not establish live mirror availability. Before a release, switch a VM of the published image to `cn` and back to `global`, and check that the environment, launchers and seeded home files follow each switch.
