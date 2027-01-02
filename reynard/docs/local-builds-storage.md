# Local Builds Storage and Rollback Proof

Recorded from a disposable SELinux-enforcing Reynard 45 bootc VM (`7.3.11-300.fc45.x86_64`, Btrfs root, UEFI/GRUB2) during Phase 2 of Part I.

## Chosen storage layout

Reynard local builds use an **isolated rootful Podman store**, separate from both the ordinary root store (`/var/lib/containers/storage`) and every user's rootless store:

- Graph root: `/var/lib/reynard-build/containers` (mode `0700`, owner `root:root`, SELinux label `container_var_lib_t`)
- Run root: `/run/reynard-build/containers` (mode `0700`, owner `root:root`, SELinux label `container_var_run_t`)
- Image tags: `localhost/reynard-build/<name>:<tag>`

Calling `bootc switch --transport containers-storage <ref>` without pointing `containers-storage` at the isolated store fails because `bootc` reads `/var/lib/containers/storage` by default. Passing `CONTAINERS_STORAGE_CONF` referencing a root-owned temporary file fixes that cleanly:

```ini
[storage]
driver = "overlay"
runroot = "/run/reynard-build/containers"
graphroot = "/var/lib/reynard-build/containers"
```

With that file exported in `CONTAINERS_STORAGE_CONF`, `bootc switch --transport containers-storage localhost/reynard-build/<name>:<tag>` reuses layers already present in ostree, stages the new deployment, and leaves both the ordinary root Podman store and user Podman stores untouched.

## Verified round trip and signature enforcement

- **Signature refusal in guest:** Replacing `ghcr.io/reynard-linux` in a temporary `/etc/containers/policy.json` with an unrelated P-256 key caused `bootc switch ghcr.io/reynard-linux/reynard-sx@sha256:3327f48e...` to fail before deployment (`cryptographic signature verification failed: invalid signature when validating ASN.1 encoded signature`, exit `1`, `status.staged == null`).
- **A → B → A:**
  - Boot A1 (`5f7f01a9-d6e5-4fbf-a0d7-9b08e777e9d6`), checksum `55a5b279...`, serial `0`, `SELINUX=Enforcing`, `greetd=active`.
  - Staged B from isolated store (`layers already present: 84; layers needed: 2 (3.9 kB)`, 8s deploy).
  - Boot B (`36b65c09-ca43-4931-aaf8-4608b27161e6`), checksum `a62b80a7...`, serial `0`, `SELINUX=Enforcing`, `greetd=active`, `/usr/share/reynard/local-build-proof-B` present.
  - Warm rebuild in isolated store reused both cached layers in `0.685s`.
  - `bootc rollback` → Boot A2 (`6609c355-b436-489b-9587-d10459f5d8d4`), checksum `55a5b279...`, serial `0`, `SELINUX=Enforcing`, `greetd=active`, `/usr/share/reynard/local-build-proof-B` absent.
  - Both unrelated images (`localhost/unrelated-root:keep` and `vmadmin`'s `localhost/unrelated-user:keep`) kept identical image IDs throughout.

## `/etc` behavior and settings strategy

Ostree versions `/etc` per deployment, so live edits made on B (`packages.json`, `channel`, `vm-marker`) did **not** leak back into A after `bootc rollback`. However, when staging B from A, ostree performed a 3-way merge of `/etc`, so live edits made on A (`vm-marker=state-A-live-before-reboot` and `vm-marker-post-stage=post-stage-on-A`) overrode B's baked `/etc` defaults.

Therefore:

1. **Applied/booted identity** always lives in `/usr/share/reynard/image/build.json` inside `/usr` (immutable per deployment, never subject to `/etc` 3-way merge).
2. **Requested administrator inputs** live in `/etc/reynard/channel`, `/etc/reynard/image/packages.json`, and `/etc/reynard/image/Containerfile`. Rolling back restores that deployment's `/etc` snapshot, while pending edits are kept separate from applied state and compared against `build.json`.
3. **Recovery sequence:** To return to the previous system, run `sudo bootc rollback` and reboot. Both its `/usr/share/reynard/image/build.json` and its own `/etc/reynard/` state return together.

## State file formats (v1)

| Path | Format |
| --- | --- |
| `/etc/reynard/channel` | `{"version":1,"channel":"stable"\|"latest"}` or `{"version":1,"channel":"dev","checkout":"/absolute/repo"}`. Missing means Stable. |
| `/etc/reynard/image/packages.json` | `{"version":1,"add":[],"remove":[]}` (sorted, unique, disjoint RPM names). Missing means empty. |
| `/etc/reynard/image/Containerfile` | Active custom recipe; `Containerfile.off` stores an inactive recipe untouched. |
| `/etc/reynard/source` | Latest shallow `main` snapshot (`.git` dropped, commit recorded in `.reynard-source.json`). |
| `/run/reynard/dev/<uid>`, `/etc/reynard/dev/<uid>` | Per-UID canonical desktop override (`try` overrides `link`; missing means `/usr/share/reynard`). |
| `/usr/share/reynard/image/build.json` | Immutable booted build identity (channel, edition, GPU, upstream/base digests, source revision/fingerprint, customization mode/fingerprint). No private paths or secrets. |

## Cache invalidation and disk budgets

- **App RPM cache** (`/var/lib/reynard-build/app-cache/<app>/<cacheKey>/`): keyed by SHA-256 of recipe hash, sorted folder git trees, target arch, snapshot/dependency label, and Fedora base digest.
- **Image builds**: fingerprinted by builder version, channel, edition, NVIDIA flag, base digest, source fingerprint, and customization fingerprint (`packages.json` canonical hash or `Containerfile` SHA-256).
- **Space preflight**: cold builds require `18 GiB` free on `/var/lib/reynard-build` (derived from measured `12 GiB` unpacked SX peak + `4 GiB` temp/layer + `2 GiB` margin); warm builds require `6 GiB`. `/tmp` requires `512 MiB`.
- **Shared runner**: installed at `/usr/share/reynard-packaging/runner/`; private mounts are staged and relabeled with `:Z` so SELinux stays enforcing without modifying `/usr` labels.
- **Engine binary**: `/usr/bin/kiln` (built from `kiln/`, Rust 2024, `#![forbid(unsafe_code)]`) implements all identity, channel, package-list, custom Containerfile, app selection, checkout validation, and local build operations.
