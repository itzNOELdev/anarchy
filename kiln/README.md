# Kiln

Kiln is Reynard's single-binary Rust (`edition = "2024"`, `#![forbid(unsafe_code)]`) helper for local system image builds and per-account desktop checkout overrides.

## Modules

- `identity.rs` — `build.json`, ostree origin parsing, 6-ref edition/GPU resolver.
- `dev_path.rs` — per-UID `/run/reynard/dev/<uid>` and `/etc/reynard/dev/<uid>` validation (admin ownership, ancestor checks, POSIX ACL checks).
- `packages.rs` — `/etc/reynard/image/packages.json` v1, removal policy, base-relative transition table, terminal guard, `dnf5` search/transaction checks, deterministic renderer.
- `source.rs` — `/etc/reynard/channel` v1, Latest shallow HTTPS snapshot, read-only Dev snapshot with mid-capture change detection.
- `select.rs` — `packaging/pins`, `# reynard:folders=`, live/local manifest matching, folder git-tree hashes, 5-tuple cache key.
- `custom.rs` — `/etc/reynard/image/Containerfile` exclusive create (`O_EXCL`), conflict-checked commit, `--off`/re-enable.
- `builder.rs` — machine lock (`flock`), space/inode preflight (Btrfs-safe), journal, isolated Podman store, RootFS DiffID lineage check, kmod/desktop/terminal checks, `bootc switch`.
- `status.rs` — unified JSON status payload for `reynard-image-status` and Den (`Settings > General > Updates`).

The Bash recipe runner (`packaging/runner/`) and `images/build_files/*.sh` stay Bash because package recipes source `lib.sh`.
