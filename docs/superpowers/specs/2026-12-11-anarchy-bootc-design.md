# Anarchy bootc distribution specification

Anarchy is a ready-to-use Fedora image mode distribution built on Ferret Linux’s Mink OS. It preserves the Hyprland and Quickshell desktop, layout, shortcuts, theming and everyday workflows from Omarchy, with Anarchy branding and wallpapers. Anarchy ships a small set of desktop apps and gives users convenient ways to add their own software.

## Release scope

| Variant | Platform | Mink base | Role |
| --- | --- | --- | --- |
| Anarchy | x86_64 / OCI linux/amd64 | `ghcr.io/ferret-linux/mink-os:latest` | Standard image for supported Intel and AMD hardware and VM testing |
| Anarchy NVIDIA | x86_64 / OCI linux/amd64 | `ghcr.io/ferret-linux/mink-os-nvidia:latest` | Same desktop and application set, with the NVIDIA stack supplied by Mink |

Resolve each base to a digest for a build and record it. Share the build recipe and desktop overlay between variants. Put any necessary NVIDIA delta next to the build rule that needs it and document the evidence for it. Use the regular Mink bases from the [Norix build matrix](https://github.com/ferret-linux/norix-os/blob/ae555f0/.github/workflows/.build.yml).

Release OCI images. Users on a compatible bootc host can switch images with `sudo bootc switch <published-image>` and reboot. Users preparing a fresh disk can use compatible external bootc installation tooling. The deliverables exclude an Anarchy installer ISO, ARM images, host package layering, in-place Arch conversion, and Omarchy’s migration history. Anarchy can reorganize inherited source freely. Preserve license notices and attribution while replacing product branding.

## Desktop and software shipped

The desktop should feel familiar to an Omarchy user on first login. Preserve the bar, launcher, notifications, controls, lock and idle behavior, clipboard, capture, window and workspace behavior, themes, relevant app dots and settings, and core keybindings. Keep the existing binding planes. Remove shortcuts, rules, policy and launchers that only serve excluded software. Keep Install, Remove, Setup, Appearance, Update and System workflows where they have a working Anarchy counterpart. A hardware control can be unavailable when the feature is absent. An installed control must have a working backend.

| Capability | Release default | Acceptance |
| --- | --- | --- |
| Terminal | Ghostty | Terminal binding, terminal desktop entries and floating command workflows open Ghostty with Anarchy defaults and user settings |
| Browser | Ferret’s patched `helium-drm` | Browser binding, web links, private windows and default handler selection work. Exercise playback on an authorized DRM test page and record platform or provisioning prerequisites |
| Files | Flea | File manager and current-directory shortcuts, directory MIME opening, file selection, and removable media access work through the appropriate app or portal |
| Editor | Neovim with LazyVim via Ferret’s `anarchy-nvim` RPMs | Editor binding and text-file opening use the packaged setup. First launch can edit a file offline with the baseline configured. Optional runtime downloads have a clear opt-in |
| Platform and desktop plumbing | Reuse what Mink provides, then add only gaps | Login, PAM, polkit, networking, Bluetooth, audio, power, display, portals, keyring, fonts, locale and accessibility essentials work under the packaged session |
| Small utilities supporting the desktop | A minimal backend per retained workflow | Clipboard, screenshots and recording work. Preserve the workflow with a small replacement backend where a bundled Omarchy app previously supplied it |

Omarchy’s package list mixes infrastructure with optional GUI and development apps. Minting a Fedora equivalent of every Arch package would preserve that mix by accident. The [Mink setup script](https://github.com/ferret-linux/mink-os/blob/main/build_files/mx-setup.sh) already lists PipeWire, WirePlumber, NetworkManager, BlueZ, Flatpak, Mise, Otter, Podman, media support and CLI utilities. Validate the exact contents and enabled services of the pinned images. Treat inherited software separately from what Anarchy adds. Keep container tooling needed by Otter.

The proposed launch baseline uses Helium for PDFs, Flea for file browsing, and adds no dedicated office suite, note app, paint app, media editor, Flatpak store, disk utility or printer GUI. Evaluate image preview, archive opening and extraction, external drives, and printing before declaring that set sufficient. If a common fresh-install task has no reasonable route, prefer a small backend or one focused app and record the gap it fills. Offer dedicated viewers, archive frontends and administrator GUIs as optional entries where appropriate. Verify browser PDF support and Flea capabilities during package integration. Exclude Omarchy’s bundled custom productivity/media apps, bundled web apps and most third-party preinstalls. Capture and other shell dependencies are evaluated by capability before removal. Packages with Omarchy names that implement the preserved desktop are port candidates.

## Configuration and state

For each setting, use the running image’s vendor baseline, apply supported administrator defaults, then apply the user’s own override. For apps with live theme data, render it on top of the vendor theme and apply user edits last at the app’s supported layer. Some apps support a whole-file user replacement instead of key merging. Document that behavior per app. An existing user config wins when the app’s native precedence says it does.

| Location | Owns |
| --- | --- |
| `/usr/share/anarchy` | Versioned QML, Hyprland modules, menus, vendor settings, themes, wallpapers, templates and shipped examples |
| `/usr/bin`, `/usr/libexec/anarchy`, `/usr/lib/systemd` | Public commands, private runtime helpers, system and user units |
| Standard vendor configuration directories under `/usr` | Package and service defaults where supported |
| `/etc` | System defaults at paths required by software and host administrator overrides. On persistent bootc deployments these can follow deployment merge semantics, so treat `/usr` as the canonical source for Anarchy-owned defaults |
| `${XDG_CONFIG_HOME:-$HOME/.config}` | User settings, custom theme sources and explicit personal overrides |
| `${XDG_STATE_HOME:-$HOME/.local/state}`, `${XDG_DATA_HOME:-$HOME/.local/share}`, `${XDG_CACHE_HOME:-$HOME/.cache}`, `$XDG_RUNTIME_DIR` | Per-user state and user-installed data, disposable cache and session scratch space, respectively |
| `/var` | Machine or service state that survives an image deployment, including system-scope data set up by supported tools |

A new account receives the desktop without copying the distro dots into home or running a home bootstrap installer. Vendor files, examples and generated fallback assets that have no user-specific input ship in the image. User-facing actions may write preferences, selected themes and app data. Ordinary app behavior may create history, cache and profile data. An image build, upgrade or rollback must preserve users’ configuration and personal data. With persistent `/etc`, prefer supported drop-ins for administrator customization and test how local edits carry over on the actual Mink base. [bootc filesystem layout](https://github.com/bootc-dev/bootc/blob/main/docs/src/bootc-filesystem.7.md)

### Choosing a configuration mechanism

1. Use native vendor configuration and includes when the packaged version supports the required precedence. Prove it with an unset user config, a conflicting user setting and a fresh vendor value.
2. Use a session entrypoint, launcher option or narrow adapter if it can arrange vendor and user layers without creating user files. Cover desktop, MIME, terminal and D-Bus activation paths as applicable. Keep XDG variables intact for unrelated apps.
3. Where an app only reads a conventional user path and treats the file as read-only, create an individual opt-out link only when the destination is absent. Respect pre-existing files, directories and symlinks, including dangling ones. Never recursively link a mutable app tree.
4. For an app that must rewrite a file and has no workable vendor support, permit a scoped sync bridge only after documenting the behavior it enables. Write as the user. Create only absent destinations or update a helper-owned file whose recorded contents still match, using a same-directory atomic replacement. Track ownership with the app, destination and last content hash, preserve manual changes or deletion, and report conflicts without replacing custom content. Treat missing ownership records conservatively. A reset is an explicit user operation with a backup or preview of what will be moved.

Prefer resolving deployment-specific defaults on login or when the app starts. Run generation on events or explicit commands and preserve the idle shell process budget. Avoid a blanket home watcher or general dotfile sync service.

| Surface | Proposed integration and proof |
| --- | --- |
| Hyprland | Port `config/hypr/hyprland.lua` into a packaged entry point. Use the existing bootstrap and module split as the starting point. Load early user switches before defaults, then vendor modules, selected theme, personal monitor/input/bindings/look and feel/autostart overrides and final toggles in an order that keeps explicit user choices effective. Confirm the configuration argument and reload behavior of the packaged version. Preserve direct user replacement as an escape hatch. Keep vendor module imports separate from user search paths |
| Quickshell | Launch the packaged shell and plugins using the session-provided distro root. Audit inherited settings, registry and live theme reads. Preserve native user settings, plugin behavior and event-based refresh. Bind the shell and its IPC client to the same packaged path |
| Theme and wallpapers | Keep Omarchy’s template and staged generation pattern. Use an image default theme at first login. For an explicit selection, retain its name and custom sources, render runtime output safely and regenerate stale output from the running image on login using the image/theme identity. Publish a complete generation before signaling subscribers. A missing built-in theme falls back visibly without deleting the user’s selection or custom files |
| Ghostty | Prove a package or launch integration that reads the vendor config, selected theme and both supported user config filenames in the intended order. The documented Linux lookup is under the user’s XDG config path, and includes have special ordering. Test actual launch and reload before settling on the adapter. [Ghostty configuration](https://ghostty.org/docs/config) |
| Helium DRM | Verify the packaged desktop ID, executable, config and policy paths, sandbox and profile behavior. Ship recommendations where the browser supports them. Preserve profile settings, default browser selection and private launch. Verify credentials and DRM provisioning per account |
| Flea | Verify real RPM, desktop ID, native config lookup, file arguments, archive/preview support and whether it writes configuration. Rely on the installed portal backend for file dialogs where needed |
| Neovim | Put vendor LazyVim config, plugin lock and tested baseline assets in the package. Use a package boot path that keeps standard user config and writable plugin/state locations functional. A user-owned init can replace the distro preset. Editing and basic use work with empty caches and no network |
| MIME, shell helpers and smaller integrations | Install desktop entries and vendor associations using supported XDG locations. Check desktop-specific precedence against user defaults, especially the existing browser indirection. Document GTK, Qt, fonts, shell prompt, WirePlumber and IME integration in the config inventory |

## Installing and updating software

| Method | Intended use | Ownership and update behavior |
| --- | --- | --- |
| Flatpak | Desktop apps | Prefer user scope for installs initiated by the menu. Clearly show scope and application ID. Remove in the same scope, preserving app data by default. Update user apps for the invoking account and update existing system installations through their regular authorization path |
| Mise | Dev runtimes and supported tools | Install and upgrade as the current user. Show the tool and version. Preserve explicit version pins and project configuration. Remove selected tool versions without rewriting unrelated project settings |
| Homebrew | Additional packages outside the host image | Reuse Mink’s supported Brew setup or expose setup on demand. Run as the owning user. Detect an initialized writable prefix before upgrading and respect pins. Use Brew’s own dependency and removal behavior |
| Official installers | Curated tools such as OpenCode and Rustup | Run the documented upstream method for the specific tool as the user. Show the source and what action will run. An entry carries its own presence and removal behavior. Include an update action only where the same install method has a supported update command |
| Otter | Container environments for other software | Reuse Mink’s Otter setup and expose supported environment creation, entry and removal where appropriate. Leave container updates outside the v1 aggregate updater |

The CLI and menus share one small catalog of typed actions and use that manager’s current inventory when deciding what is installed. If one tool is present through multiple methods, identify the method being changed. Image-owned packages appear as part of the image instead of as removable user software. Existing user-installed software survives the image lifecycle. The shell should show status and launch interactive package operations in a terminal. DNF is for image construction.

`anarchy update` runs the image and eligible software updates in one invocation. Run `sudo bootc upgrade` for the image and use the invoking user’s environment for user-owned managers. Report each component as updated, current, skipped or failed with an actionable error message where applicable. Use bootc status to identify a staged deployment and offer a separate reboot action. Complete independent components after a handled partial failure, return failure when any requested component fails, and retain a successfully staged image. An unavailable optional manager is a skip. Repeating the command is safe. No automatic desktop restart or reboot is part of update. The previous deployment is recoverable with bootc rollback and reboot. Installed user software and personal files stay on their own lifecycle during rollback. [bootc upgrade](https://bootc.dev/bootc/man/bootc-upgrade.8.html), [bootc filesystem layout](https://github.com/bootc-dev/bootc/blob/main/docs/src/bootc-filesystem.7.md)

## Build, trust and release acceptance

Use Norix as the workflow reference for build, optional rechunking, push, signing and verification. Build both variants from one source revision. Record source SHA, base and output digests, and installed RPM versions. Sign and verify the exact candidate digests before updating public tags, keep an earlier known-good digest for each variant, and document the exact signing verification users can perform. Distinguish registry signature verification from policy enforced by the deployed bootc host. Verify both if claiming both. [Norix workflows](https://github.com/ferret-linux/norix-os/tree/ae555f0/.github/workflows)

Release requires both images to lint and boot, the core desktop and four default apps to work on first login, and an upgrade to a new image to apply new defaults without losing user settings. Test a fresh account and a populated account on the same system, a real bootc switch from supported Mink, a subsequent update and rollback, and working NVIDIA acceleration on real supported hardware. Record the tested combinations and publish the exact image references, user override paths, software workflows and recovery commands.

The initial package inventory, actual RPM and desktop IDs, exact registry and tags, published signing key/policy, NVIDIA/Secure Boot coverage inherited from Mink, and per-app adapter mechanics must be established by implementation evidence. The four app defaults, base family, variant count and lifecycle rules are settled.
