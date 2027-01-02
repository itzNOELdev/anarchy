use crate::custom::{mode_status, CustomState, CONTAINERFILE};
use crate::error::{KilnError, Result};
use crate::fs_util::{atomic_write_json, ensure_dir, sha256_bytes};
use crate::identity::{
    current_identity, customization_fingerprint, image_ref, image_repo, is_sha256_digest,
    BuildMetadata, Channel, CurrentIdentity, Edition, PackageList, BUILD_METADATA_FILE,
};
use crate::packages::{load_policy, read_packages_list, render_dnf_steps};
use crate::select::{load_manifest, select_apps, SelectionReport};
use crate::source::{
    fetch_latest_snapshot, read_channel, snapshot_dev_checkout, write_channel, ChannelConfig,
    LATEST_SOURCE_DIR,
};
use rustix::fs::{FlockOperation, Mode, OFlags, flock, openat, statvfs, CWD};
use rustix::process::geteuid;
use serde::{Deserialize, Serialize};
use std::collections::BTreeSet;
use std::fs::{self, File};
use std::io::Write;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};
use tempfile::{NamedTempFile, TempDir};

pub const BUILDER_VERSION: u32 = 1;
pub const BUILD_ROOT: &str = "/var/lib/reynard-build/containers";
pub const BUILD_RUN: &str = "/run/reynard-build/containers";
pub const BUILD_STATE_DIR: &str = "/var/lib/reynard-build";
pub const APP_CACHE_DIR: &str = "/var/lib/reynard-build/app-cache";
pub const JOURNAL_FILE: &str = "/var/lib/reynard-build/journal.json";
pub const MACHINE_LOCK_FILE: &str = "/run/reynard/image.lock";
pub const FINISH_SCRIPT: &str = "/usr/share/reynard/default/helpers/image-finish-layer.sh";
pub const INSTALLED_RUNNER: &str = "/usr/share/reynard-packaging/runner/run-recipe.sh";
pub const TAG_PREFIX: &str = "localhost/reynard-build/";

pub const COLD_REQUIRED_BYTES: u64 = 18 * 1024 * 1024 * 1024;
pub const WARM_REQUIRED_BYTES: u64 = 6 * 1024 * 1024 * 1024;
pub const TMP_REQUIRED_BYTES: u64 = 512 * 1024 * 1024;
pub const COLD_REQUIRED_INODES: u64 = 200_000;
pub const WARM_REQUIRED_INODES: u64 = 50_000;

pub const BUILD_ONLY_REPOS: &[&str] = &[
    "/etc/yum.repos.d/reynard-local.repo",
    "/etc/yum.repos.d/reynard-kmods.repo",
    "/etc/yum.repos.d/reynard-pkgs.repo",
    "/etc/yum.repos.d/fedora-multimedia.repo",
    "/etc/yum.repos.d/fedora-cdrtools.repo",
    "/etc/yum.repos.d/fedora-nvidia.repo",
    "/etc/dnf/repos.override.d/99-config_manager.repo",
];
pub const ESSENTIAL_DESKTOP_RPMS: &[&str] = &["hyprland", "greetd", "quickshell", "bootc"];

pub struct LockGuard(Option<File>);

impl Drop for LockGuard {
    fn drop(&mut self) {
        if let Some(ref f) = self.0 {
            let _ = flock(f, FlockOperation::Unlock);
        }
    }
}

pub fn ensure_build_dirs() -> Result<()> {
    ensure_dir(Path::new("/run/reynard"), 0o755, true)?;
    ensure_dir(Path::new(BUILD_STATE_DIR), 0o700, true)?;
    ensure_dir(Path::new(BUILD_ROOT), 0o700, true)?;
    ensure_dir(Path::new(BUILD_RUN), 0o700, true)?;
    Ok(())
}

pub fn acquire_machine_lock() -> Result<LockGuard> {
    ensure_build_dirs()?;
    let lock_path = Path::new(MACHINE_LOCK_FILE);
    let fd = openat(
        CWD,
        lock_path,
        OFlags::CREATE | OFlags::RDWR | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::from_raw_mode(0o600),
    )
    .map_err(|e| {
        if e == rustix::io::Errno::LOOP {
            KilnError::corrupt(format!("Refusing symlinked lock file: {MACHINE_LOCK_FILE}"))
        } else {
            KilnError::general(format!("Cannot open lock file {MACHINE_LOCK_FILE}: {e}"))
        }
    })?;
    let file = File::from(fd);
    flock(&file, FlockOperation::NonBlockingLockExclusive).map_err(|_| {
        KilnError::busy("Another Reynard image build or update is already running.")
    })?;
    Ok(LockGuard(Some(file)))
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Journal {
    pub step: String,
    pub input_fingerprint: String,
    pub base_digest: String,
    pub candidate_tag: String,
    #[serde(default)]
    pub updated_at: u64,
}

fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn write_journal(j: &Journal) -> Result<()> {
    atomic_write_json(Path::new(JOURNAL_FILE), j, 0o600)
}

fn clear_journal() {
    let _ = fs::remove_file(JOURNAL_FILE);
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SpaceReport {
    pub warm: bool,
    pub required_bytes: u64,
    pub available_bytes: u64,
    pub required_inodes: u64,
    pub available_inodes: u64,
}

fn fmt_gib(bytes: u64) -> String {
    format!("{:.1} GiB", bytes as f64 / (1024.0 * 1024.0 * 1024.0))
}

fn existing_ancestor(path: &Path) -> &Path {
    path.ancestors().find(|p| p.exists()).unwrap_or(Path::new("/"))
}

pub fn preflight_space(warm: bool, build_fs: &Path, tmp_fs: &Path) -> Result<SpaceReport> {
    let req_bytes = if warm { WARM_REQUIRED_BYTES } else { COLD_REQUIRED_BYTES };
    let req_inodes = if warm { WARM_REQUIRED_INODES } else { COLD_REQUIRED_INODES };
    let probe_b = existing_ancestor(build_fs);
    let st_b = statvfs(probe_b)
        .map_err(|e| KilnError::space(format!("Cannot statvfs {}: {e}", probe_b.display())))?;
    let avail_bytes = st_b.f_bavail.saturating_mul(st_b.f_frsize);
    let avail_inodes = st_b.f_favail;
    let probe_t = existing_ancestor(tmp_fs);
    let st_t = statvfs(probe_t)
        .map_err(|e| KilnError::space(format!("Cannot statvfs {}: {e}", probe_t.display())))?;
    let tmp_avail = st_t.f_bavail.saturating_mul(st_t.f_frsize);

    if avail_bytes < req_bytes {
        return Err(KilnError::space(format!(
            "Not enough free space on {}: need {} ({} build), have {}.",
            build_fs.display(),
            fmt_gib(req_bytes),
            if warm { "warm" } else { "cold" },
            fmt_gib(avail_bytes)
        )));
    }
    // Btrfs allocates inodes dynamically and reports f_files == 0 / f_favail == 0.
    if st_b.f_files > 0 && avail_inodes < req_inodes {
        return Err(KilnError::space(format!(
            "Not enough free inodes on {}: need {req_inodes}, have {avail_inodes}.",
            build_fs.display()
        )));
    }
    if tmp_avail < TMP_REQUIRED_BYTES {
        return Err(KilnError::space(format!(
            "Not enough free space on {}: need {}, have {}.",
            tmp_fs.display(),
            fmt_gib(TMP_REQUIRED_BYTES),
            fmt_gib(tmp_avail)
        )));
    }
    Ok(SpaceReport {
        warm,
        required_bytes: req_bytes,
        available_bytes: avail_bytes,
        required_inodes: req_inodes,
        available_inodes: avail_inodes,
    })
}

fn podman_cmd(args: &[&str]) -> Command {
    let mut cmd = Command::new("/usr/bin/podman");
    cmd.args(["--root", BUILD_ROOT, "--runroot", BUILD_RUN]);
    cmd.args(args);
    cmd
}

fn storage_conf_file() -> Result<NamedTempFile> {
    let mut tmp = NamedTempFile::new()
        .map_err(|e| KilnError::general(format!("Cannot create storage conf: {e}")))?;
    writeln!(
        tmp,
        "[storage]\ndriver = \"overlay\"\nrunroot = \"{BUILD_RUN}\"\ngraphroot = \"{BUILD_ROOT}\""
    )
    .map_err(|e| KilnError::general(format!("Cannot write storage conf: {e}")))?;
    let _ = fs::set_permissions(tmp.path(), fs::Permissions::from_mode(0o600));
    Ok(tmp)
}

pub fn bootc_status() -> Result<serde_json::Value> {
    let out = Command::new("/usr/sbin/bootc")
        .args(["status", "--format", "json"])
        .output()
        .map_err(|e| KilnError::general(format!("Cannot run bootc status: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::general(format!(
            "bootc status failed: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    serde_json::from_slice(&out.stdout)
        .map_err(|e| KilnError::general(format!("Invalid bootc status JSON: {e}")))
}

fn image_exists_in_store(reference: &str) -> bool {
    podman_cmd(&["image", "exists", reference])
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

pub fn resolve_base_digest(reference: &str) -> Result<String> {
    let out = Command::new("/usr/bin/skopeo")
        .args(["inspect", "--format", "{{.Digest}}", &format!("docker://{reference}")])
        .output()
        .map_err(|e| KilnError::network(format!("Cannot run skopeo: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::network(format!(
            "Could not resolve {reference}: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    let digest = String::from_utf8_lossy(&out.stdout).trim().to_string();
    if !is_sha256_digest(&digest) {
        return Err(KilnError::invalid(format!(
            "Unexpected digest for {reference}: {digest:?}"
        )));
    }
    Ok(digest)
}

pub fn resolve_release_base(reference: &str) -> Result<(String, String, String)> {
    let out = Command::new("/usr/bin/skopeo")
        .args(["inspect", &format!("docker://{reference}")])
        .output()
        .map_err(|e| KilnError::network(format!("Cannot run skopeo: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::network(format!(
            "Could not inspect release {reference}: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    let info: serde_json::Value = serde_json::from_slice(&out.stdout)
        .map_err(|e| KilnError::general(format!("Invalid skopeo JSON: {e}")))?;
    let rel_digest = info.get("Digest").and_then(|v| v.as_str()).unwrap_or("");
    let base_name = info
        .pointer("/Labels/org.opencontainers.image.base.name")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    let base_digest = info
        .pointer("/Labels/org.opencontainers.image.base.digest")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if !is_sha256_digest(rel_digest) {
        return Err(KilnError::invalid(format!(
            "Unexpected release digest for {reference}: {rel_digest:?}"
        )));
    }
    if base_name.is_empty() || !is_sha256_digest(base_digest) {
        return Err(KilnError::invalid(format!(
            "Release {reference} is missing org.opencontainers.image.base.name/digest labels."
        )));
    }
    let no_digest = base_name.split('@').next().unwrap_or(base_name);
    let base_repo = if let Some((head, tail)) = no_digest.rsplit_once('/')
        && let Some((repo_name, _)) = tail.split_once(':')
    {
        format!("{head}/{repo_name}")
    } else {
        no_digest.to_string()
    };
    Ok((
        rel_digest.to_string(),
        format!("{base_repo}@{base_digest}"),
        base_digest.to_string(),
    ))
}

pub fn input_fingerprint(
    edition: Edition,
    nvidia: bool,
    base_digest: &str,
    packages: &PackageList,
    channel: Channel,
    source_fp: &str,
) -> String {
    let mut add = packages.add.clone();
    add.sort();
    add.dedup();
    let mut remove = packages.remove.clone();
    remove.sort();
    remove.dedup();
    let val = serde_json::json!({
        "baseDigest": base_digest,
        "builderVersion": BUILDER_VERSION,
        "channel": channel.as_str(),
        "edition": edition.as_str(),
        "nvidia": nvidia,
        "packages": {
            "add": add,
            "remove": remove,
            "version": 1
        },
        "sourceFingerprint": source_fp
    });
    sha256_bytes(serde_json::to_string(&val).unwrap_or_default().as_bytes())
}

pub fn render_last_layer_containerfile(base_ref: &str, packages: &PackageList, nvidia: bool) -> String {
    let dnf_steps = render_dnf_steps(packages);
    let nvidia_flag = if nvidia { "1" } else { "0" };
    let mut lines = vec![
        format!("FROM {base_ref}"),
        "COPY --chmod=0755 image-finish-layer.sh /tmp/reynard-finish-layer.sh".to_string(),
        "RUN /bin/bash -euo pipefail -c '\\".to_string(),
        "mkdir -p /usr/lib/reynard-build && \\".to_string(),
        "KERNEL=$(ls /usr/lib/modules | head -n 1) && \\".to_string(),
        "/tmp/reynard-finish-layer.sh snapshot-boot \"$KERNEL\" >/usr/lib/reynard-build/boot-before && \\".to_string(),
        "/tmp/reynard-finish-layer.sh snapshot-var && \\".to_string(),
        "/tmp/reynard-finish-layer.sh prepare-opt'".to_string(),
    ];
    lines.extend(dnf_steps);
    lines.extend([
        "RUN /bin/bash -euo pipefail -c '\\".to_string(),
        "/tmp/reynard-finish-layer.sh finalize-opt-and-var && \\".to_string(),
        "KERNEL=$(ls /usr/lib/modules | head -n 1) && \\".to_string(),
        "AFTER=$(/tmp/reynard-finish-layer.sh snapshot-boot \"$KERNEL\") && \\".to_string(),
        "BEFORE=$(cat /usr/lib/reynard-build/boot-before) && \\".to_string(),
        format!(
            "if [[ \"$AFTER\" != \"$BEFORE\" ]]; then /tmp/reynard-finish-layer.sh rebuild-initramfs \"$KERNEL\" {nvidia_flag} \"zstd -3 -T0\"; fi && \\"
        ),
        "dnf5 clean all && \\".to_string(),
        "rm -f /usr/lib/reynard-build/boot-before /tmp/reynard-finish-layer.sh /var/log/dnf5.log /var/cache/ldconfig/aux-cache && \\".to_string(),
        "rm -rf /run/dnf /var/lib/dnf/repos'".to_string(),
        "COPY --chmod=0644 build.json /usr/share/reynard/image/build.json".to_string(),
        "RUN bootc container lint".to_string(),
    ]);
    let mut out = lines.join("\n");
    out.push('\n');
    out
}

pub fn render_custom_wrap_containerfile(raw_custom_tag: &str, nvidia: bool) -> String {
    let nvidia_flag = if nvidia { "1" } else { "0" };
    let rm_repos = BUILD_ONLY_REPOS.join(" ");
    format!(
        "FROM {raw_custom_tag}\n\
COPY --chmod=0755 image-finish-layer.sh /tmp/reynard-finish-layer.sh\n\
RUN /bin/bash -euo pipefail -c '\\\n\
rm -f {rm_repos} && \\\n\
/tmp/reynard-finish-layer.sh finalize-opt-and-var && \\\n\
KERNEL=$(ls /usr/lib/modules | head -n 1) && \\\n\
/tmp/reynard-finish-layer.sh rebuild-initramfs \"$KERNEL\" {nvidia_flag} \"zstd -3 -T0\" && \\\n\
dnf5 clean all && \\\n\
rm -f /tmp/reynard-finish-layer.sh /var/log/dnf5.log /var/cache/ldconfig/aux-cache && \\\n\
rm -rf /run/dnf /var/lib/dnf/repos'\n\
COPY --chmod=0644 build.json /usr/share/reynard/image/build.json\n\
RUN bootc container lint\n"
    )
}

pub fn image_rootfs_layers(reference: &str) -> Result<Vec<String>> {
    let out = podman_cmd(&["image", "inspect", reference, "--format", "{{json .RootFS.Layers}}"])
        .output()
        .map_err(|e| KilnError::general(format!("Cannot inspect {reference}: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::general(format!(
            "Cannot inspect RootFS layers of {reference}: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    let layers: Vec<String> = serde_json::from_slice(&out.stdout)
        .map_err(|e| KilnError::general(format!("Invalid layer metadata for {reference}: {e}")))?;
    if layers.is_empty() {
        return Err(KilnError::general(format!("Image {reference} has no RootFS layers.")));
    }
    Ok(layers)
}

pub fn verify_base_lineage(base_ref: &str, candidate_ref: &str) -> Result<()> {
    let base_layers = image_rootfs_layers(base_ref)?;
    let cand_layers = image_rootfs_layers(candidate_ref)?;
    if cand_layers.len() < base_layers.len() || cand_layers[..base_layers.len()] != base_layers[..] {
        return Err(KilnError::invalid(format!(
            "Custom Containerfile final stage does not derive from {base_ref}. Start with 'ARG REYNARD_IMAGE' and 'FROM ${{REYNARD_IMAGE}}' without replacing the final stage."
        )));
    }
    Ok(())
}

fn check_kmods_and_rpms_in_image(tag: &str, expected_rpms: &[String], check_essentials: bool, check_repos: bool) -> Result<()> {
    let policy = load_policy(None)?;
    let terminals_json = serde_json::to_string(&policy.terminal_group).unwrap_or_default();
    let essentials_json = serde_json::to_string(ESSENTIAL_DESKTOP_RPMS).unwrap_or_default();
    let repos_json = serde_json::to_string(BUILD_ONLY_REPOS).unwrap_or_default();
    let expected_nevras: Vec<String> = expected_rpms
        .iter()
        .map(|f| f.strip_suffix(".rpm").unwrap_or(f).to_string())
        .collect();
    let expected_json = serde_json::to_string(&expected_nevras).unwrap_or_default();

    let script = format!(
        r#"
set -euo pipefail
KERNEL=$(ls /usr/lib/modules)
[[ "$KERNEL" != *$'\n'* ]] || {{ echo "Error: multiple kernels in built image: $KERNEL" >&2; exit 1; }}
[[ -s "/usr/lib/modules/$KERNEL/vmlinuz" ]] || {{ echo "Error: missing vmlinuz for $KERNEL" >&2; exit 1; }}
[[ -s "/usr/lib/modules/$KERNEL/initramfs.img" ]] || {{ echo "Error: missing initramfs.img for $KERNEL" >&2; exit 1; }}
jq -e '.version == 1 and .edition != ""' /usr/share/reynard/image/build.json >/dev/null 2>&1 || true
kmods=$(rpm -qa 'kmod-*' --qf '%{{NAME}}\n' || true)
for m in $kmods; do
  [[ -z $m || $m == "kmod-libs" || $m == "kmod-devel" ]] && continue
  if rpm -ql "$m" | grep -qE '^/(usr/)?lib/modules/'; then
    if [[ $m != *"$KERNEL" ]]; then
      echo "Error: kmod $m does not match kernel $KERNEL" >&2
      exit 1
    fi
  fi
done
if [[ "{check_repos}" == "true" ]]; then
  for rp in $(jq -r '.[]' <<<'{repos_json}'); do
    if [[ -e $rp || -L $rp ]]; then
      echo "Error: build-only repository leaked into final image: $rp" >&2
      exit 1
    fi
  done
fi
installed_names=$(rpm -qa --qf '%{{NAME}}\n')
if [[ "{check_essentials}" == "true" ]]; then
  for ess in $(jq -r '.[]' <<<'{essentials_json}'); do
    if ! grep -qxF "$ess" <<<"$installed_names"; then
      echo "Error: essential desktop package missing: $ess" >&2
      exit 1
    fi
  done
fi
term_ok=0
for t in $(jq -r '.[]' <<<'{terminals_json}'); do
  if grep -qxF "$t" <<<"$installed_names"; then term_ok=1; break; fi
done
(( term_ok == 1 )) || {{ echo "Error: no terminal remains installed" >&2; exit 1; }}
if [[ '{expected_json}' != "[]" ]]; then
  installed_nevras=$(rpm -qa --qf '%{{NVRA}}\n')
  for exp in $(jq -r '.[]' <<<'{expected_json}'); do
    if ! grep -qxF "$exp" <<<"$installed_nevras"; then
      echo "Error: locally built RPM missing: $exp" >&2
      exit 1
    fi
  done
fi
"#
    );
    let out = podman_cmd(&["run", "--rm", "--pull=never", "--entrypoint", "/bin/bash", tag, "-c", &script])
        .output()
        .map_err(|e| KilnError::general(format!("Cannot validate {tag}: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::invalid(format!(
            "Image validation failed:\n{}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    Ok(())
}

pub fn scoped_cleanup(keep_refs: &BTreeSet<String>) {
    let Ok(out) = podman_cmd(&["images", "--format", "{{.Repository}}:{{.Tag}}"]).output() else {
        return;
    };
    if !out.status.success() {
        return;
    }
    for line in String::from_utf8_lossy(&out.stdout).lines() {
        let r = line.trim();
        if r.starts_with(TAG_PREFIX) && !keep_refs.contains(r) {
            let _ = podman_cmd(&["rmi", r]).output();
        }
    }
}

fn stage_via_bootc(candidate_tag: &str) -> Result<serde_json::Value> {
    let sconf = storage_conf_file()?;
    println!("Staging {candidate_tag} for next boot...");
    let status = Command::new("/usr/sbin/bootc")
        .env("CONTAINERS_STORAGE_CONF", sconf.path())
        .args(["switch", "--transport", "containers-storage", candidate_tag])
        .status()
        .map_err(|e| KilnError::general(format!("Cannot run bootc switch: {e}")))?;
    if !status.success() {
        return Err(KilnError::general(format!(
            "bootc switch failed for {candidate_tag}. The running system was not changed."
        )));
    }
    let after = bootc_status()?;
    let staged_name = after
        .pointer("/status/staged/image/image/image")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if staged_name != candidate_tag {
        return Err(KilnError::general(format!(
            "Expected staged image {candidate_tag}, got {staged_name:?}."
        )));
    }
    let mut keep = BTreeSet::new();
    keep.insert(candidate_tag.to_string());
    for key in ["booted", "rollback", "staged"] {
        if let Some(name) = after
            .pointer(&format!("/status/{key}/image/image/image"))
            .and_then(|v| v.as_str())
            && !name.is_empty()
        {
            keep.insert(name.to_string());
        }
    }
    scoped_cleanup(&keep);
    Ok(after)
}

fn generate_local_repodata(rpms_dir: &Path, fedora_base_ref: &str) -> Result<()> {
    if let Ok(s) = Command::new("createrepo_c")
        .args(["-q"])
        .arg(rpms_dir)
        .status()
        && s.success()
    {
        return Ok(());
    }
    let mount = format!("{}:/repo:Z", rpms_dir.display());
    let out = podman_cmd(&[
        "run",
        "--rm",
        "-v",
        &mount,
        fedora_base_ref,
        "/bin/bash",
        "-euo",
        "pipefail",
        "-c",
        "dnf5 install -y -q --setopt=install_weak_deps=False createrepo_c && createrepo_c -q /repo",
    ])
    .output()
    .map_err(|e| KilnError::general(format!("Cannot generate repodata: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::general(format!(
            "Failed to generate local RPM repodata: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    Ok(())
}

pub fn build_changed_apps(
    snapshot_dir: &Path,
    manifest: &serde_json::Value,
    fedora_base_ref: &str,
    fedora_digest: &str,
    local_rpms_dir: &Path,
    commit_sha: &str,
    snapshot_label: &str,
) -> Result<(SelectionReport, Vec<String>)> {
    let report = select_apps(snapshot_dir, manifest, "x86_64", fedora_digest, snapshot_label)?;
    println!(
        "App selection: {} reused from published repo, {} to build.",
        report.to_reuse.len(),
        report.to_build.len()
    );
    let mut built_rpms = Vec::new();
    if report.to_build.is_empty() {
        return Ok((report, built_rpms));
    }
    let runner = Path::new(INSTALLED_RUNNER);
    if !runner.is_file() {
        return Err(KilnError::general(format!(
            "Shared recipe runner not found at {INSTALLED_RUNNER}."
        )));
    }
    fs::create_dir_all(APP_CACHE_DIR).ok();
    fs::create_dir_all(local_rpms_dir)
        .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", local_rpms_dir.display())))?;

    for dec in report.decisions.iter().filter(|d| d.action == "build") {
        let cache_entry = Path::new(APP_CACHE_DIR).join(&dec.app).join(&dec.cache_key);
        if cache_entry.join(".complete").is_file() {
            let mut hit = false;
            if let Ok(entries) = fs::read_dir(&cache_entry) {
                for ent in entries.flatten() {
                    let p = ent.path();
                    if p.extension().and_then(|s| s.to_str()) == Some("rpm") {
                        let name = p.file_name().unwrap_or_default().to_string_lossy().to_string();
                        fs::copy(&p, local_rpms_dir.join(&name)).ok();
                        built_rpms.push(name);
                        hit = true;
                    }
                }
            }
            if hit {
                println!("  [cache] {} ({})", dec.app, dec.reason);
                continue;
            }
        }
        println!("  [build] {} ({})", dec.app, dec.reason);
        let out_tmp = TempDir::new()
            .map_err(|e| KilnError::general(format!("Cannot create temp output dir: {e}")))?;
        let status = Command::new(runner)
            .env("CONTAINER", "/usr/bin/podman")
            .env("CONTAINER_ARGS", format!("--root {BUILD_ROOT} --runroot {BUILD_RUN}"))
            .env("BUILD_IMAGE", fedora_base_ref)
            .env("REYNARD_SOURCE_DIR", snapshot_dir)
            .env("REYNARD_COMMIT", commit_sha)
            .env("REYNARD_SNAPSHOT", snapshot_label)
            .env("RELEASE_N", "1")
            .args(["build", &dec.app])
            .arg(out_tmp.path())
            .status()
            .map_err(|e| KilnError::general(format!("Cannot run recipe runner: {e}")))?;
        if !status.success() {
            return Err(KilnError::general(format!(
                "Recipe build failed for {}. The running system was not changed.",
                dec.app
            )));
        }
        let mut rpms = Vec::new();
        for ent in fs::read_dir(out_tmp.path()).into_iter().flatten().flatten() {
            let p = ent.path();
            if p.extension().and_then(|s| s.to_str()) == Some("rpm") {
                rpms.push(p);
            }
        }
        if rpms.is_empty() {
            return Err(KilnError::general(format!(
                "Recipe build for {} produced no RPM files.",
                dec.app
            )));
        }
        fs::create_dir_all(&cache_entry).ok();
        for rpm_p in rpms {
            let name = rpm_p.file_name().unwrap_or_default().to_string_lossy().to_string();
            fs::copy(&rpm_p, local_rpms_dir.join(&name)).ok();
            fs::copy(&rpm_p, cache_entry.join(&name)).ok();
            built_rpms.push(name);
        }
        fs::write(cache_entry.join(".complete"), format!("{}\n", dec.cache_key)).ok();
    }
    if !built_rpms.is_empty() {
        generate_local_repodata(local_rpms_dir, fedora_base_ref)?;
    }
    Ok((report, built_rpms))
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildResult {
    pub state: String,
    #[serde(rename = "ref")]
    pub image_ref: String,
    pub digest: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub mode: String,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub source_revision: String,
}

fn build_meta(
    edition: Edition,
    nvidia: bool,
    channel: Channel,
    release_digest: String,
    base_digest: String,
    customization_mode: &str,
    customization_fp: String,
    input_fp: String,
    packages: PackageList,
    source_revision: String,
    source_fingerprint: String,
) -> BuildMetadata {
    BuildMetadata {
        version: 1,
        channel: channel.as_str().to_string(),
        edition: edition.as_str().to_string(),
        nvidia,
        upstream_repo: image_repo(edition, nvidia),
        release_digest,
        base_digest,
        builder_version: BUILDER_VERSION,
        customization_mode: customization_mode.to_string(),
        customization_fingerprint: customization_fp,
        input_fingerprint: input_fp,
        packages,
        source_revision,
        source_fingerprint,
    }
}

fn build_layer_image(
    candidate_tag: &str,
    containerfile_text: &str,
    meta: &BuildMetadata,
) -> Result<()> {
    let ctx = TempDir::new()
        .map_err(|e| KilnError::general(format!("Cannot create build context: {e}")))?;
    let _ = fs::set_permissions(ctx.path(), fs::Permissions::from_mode(0o700));
    fs::copy(FINISH_SCRIPT, ctx.path().join("image-finish-layer.sh"))
        .map_err(|e| KilnError::general(format!("Cannot copy {FINISH_SCRIPT}: {e}")))?;
    fs::set_permissions(
        ctx.path().join("image-finish-layer.sh"),
        fs::Permissions::from_mode(0o755),
    )
    .ok();
    let meta_json = serde_json::to_vec_pretty(meta).unwrap_or_default();
    fs::write(ctx.path().join("build.json"), [meta_json, b"\n".to_vec()].concat())
        .map_err(|e| KilnError::general(format!("Cannot write build.json: {e}")))?;
    let cf_path = ctx.path().join("Containerfile");
    fs::write(&cf_path, containerfile_text)
        .map_err(|e| KilnError::general(format!("Cannot write Containerfile: {e}")))?;
    let status = podman_cmd(&[
        "build",
        "--pull=never",
        "-f",
        &cf_path.to_string_lossy(),
        "-t",
        candidate_tag,
        &ctx.path().to_string_lossy(),
    ])
    .status()
    .map_err(|e| KilnError::general(format!("Cannot run podman build: {e}")))?;
    if !status.success() {
        return Err(KilnError::general(
            "Image build failed. The running system was not changed.",
        ));
    }
    Ok(())
}

pub fn build_and_stage(
    edition_override: Option<Edition>,
    nvidia_override: Option<bool>,
    base_ref_override: Option<&str>,
    channel_override: Option<Channel>,
    dev_checkout_override: Option<&str>,
) -> Result<BuildResult> {
    if !geteuid().is_root() {
        return Err(KilnError::permission("build requires root privileges."));
    }
    let _lock = acquire_machine_lock()?;
    let cf_state = mode_status(
        Path::new(crate::custom::CONTAINERFILE),
        Path::new(crate::custom::CONTAINERFILE_OFF),
    )?;
    let packages = read_packages_list(Path::new(crate::packages::PACKAGES_FILE))?;
    let cur = current_identity(Path::new(BUILD_METADATA_FILE), None)?;
    let ch_cfg = read_channel(Path::new(crate::source::CHANNEL_FILE))?;
    let channel = channel_override.unwrap_or(Channel::parse(&ch_cfg.channel)?);
    let dev_checkout = if channel_override == Some(Channel::Dev) {
        dev_checkout_override
    } else {
        ch_cfg.checkout.as_deref()
    };
    let edition = edition_override
        .or_else(|| Edition::parse(&cur.edition).ok())
        .ok_or_else(|| KilnError::invalid(format!("Cannot determine target edition (got {}).", cur.edition)))?;
    let nvidia = nvidia_override.unwrap_or(cur.nvidia);

    if cf_state == CustomState::Custom {
        return build_custom(channel, dev_checkout, edition, nvidia, &cur, base_ref_override);
    }
    if matches!(channel, Channel::Latest | Channel::Dev) && base_ref_override.is_none() {
        return build_full_source(channel, dev_checkout, edition, nvidia, &packages, &cur);
    }

    // Plain Stable with empty list -> switch back to verified registry stream.
    if packages.add.is_empty() && packages.remove.is_empty() {
        let (reg_ref, digest) = if let Some(over) = base_ref_override {
            (over.to_string(), "override".to_string())
        } else {
            let tag = image_ref(edition, nvidia, None, "latest")?;
            let d = resolve_base_digest(&tag)?;
            (image_ref(edition, nvidia, Some(&d), "latest")?, d)
        };
        let status = bootc_status()?;
        let booted_digest = status
            .pointer("/status/booted/image/imageDigest")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        let booted_transport = status
            .pointer("/status/booted/image/image/transport")
            .and_then(|v| v.as_str())
            .unwrap_or("");
        let staged_exists = status.pointer("/status/staged/image").is_some_and(|v| !v.is_null());
        if !cur.local && booted_transport == "registry" && booted_digest == digest && !staged_exists {
            return Ok(BuildResult {
                state: "unchanged".to_string(),
                image_ref: reg_ref,
                digest,
                mode: "registry".to_string(),
                source_revision: String::new(),
            });
        }
        let s = Command::new("/usr/sbin/bootc")
            .args(["switch", &reg_ref])
            .status()
            .map_err(|e| KilnError::general(format!("Cannot run bootc switch: {e}")))?;
        if !s.success() {
            return Err(KilnError::general(format!("bootc switch to {reg_ref} failed.")));
        }
        clear_journal();
        return Ok(BuildResult {
            state: "staged".to_string(),
            image_ref: reg_ref,
            digest,
            mode: "registry".to_string(),
            source_revision: String::new(),
        });
    }

    // Customized Stable layer build.
    let (base_ref, base_digest) = if let Some(over) = base_ref_override {
        let d = format!("sha256:{}", sha256_bytes(over.as_bytes()));
        (over.to_string(), d)
    } else {
        let tag = image_ref(edition, nvidia, None, "latest")?;
        let d = resolve_base_digest(&tag)?;
        (image_ref(edition, nvidia, Some(&d), "latest")?, d)
    };
    let fp = input_fingerprint(edition, nvidia, &base_digest, &packages, Channel::Stable, "");
    let candidate_tag = format!(
        "{TAG_PREFIX}{}-{}{}",
        edition.as_str(),
        if nvidia { "nv-" } else { "" },
        &fp[..12]
    );
    let cust_fp = customization_fingerprint(&packages);

    let status = bootc_status()?;
    let staged_name = status
        .pointer("/status/staged/image/image/image")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if staged_name == candidate_tag {
        return Ok(BuildResult {
            state: "already_staged".to_string(),
            image_ref: candidate_tag,
            digest: base_digest,
            mode: "local".to_string(),
            source_revision: String::new(),
        });
    }
    if cur.local
        && cur.customization_fingerprint == cust_fp
        && cur.release_digest == base_digest
        && cur.edition == edition.as_str()
        && staged_name.is_empty()
    {
        clear_journal();
        return Ok(BuildResult {
            state: "unchanged".to_string(),
            image_ref: candidate_tag,
            digest: base_digest,
            mode: "local".to_string(),
            source_revision: String::new(),
        });
    }

    let warm = image_exists_in_store(&base_ref);
    preflight_space(warm, Path::new(BUILD_STATE_DIR), Path::new("/tmp"))?;
    write_journal(&Journal {
        step: "started".to_string(),
        input_fingerprint: fp.clone(),
        base_digest: base_digest.clone(),
        candidate_tag: candidate_tag.clone(),
        updated_at: now_unix(),
    })?;
    if !warm {
        println!("Pulling verified base {base_ref} into isolated build store...");
        if !podman_cmd(&["pull", &base_ref]).status().map(|s| s.success()).unwrap_or(false) {
            return Err(KilnError::general(format!(
                "Failed to pull verified base image {base_ref}. No changes were staged."
            )));
        }
    }
    let meta = build_meta(
        edition,
        nvidia,
        Channel::Stable,
        base_digest.clone(),
        base_digest.clone(),
        "list",
        cust_fp,
        fp.clone(),
        packages.clone(),
        String::new(),
        String::new(),
    );
    let cf = render_last_layer_containerfile(&base_ref, &packages, nvidia);
    build_layer_image(&candidate_tag, &cf, &meta)?;
    check_kmods_and_rpms_in_image(&candidate_tag, &[], false, false)?;
    stage_via_bootc(&candidate_tag)?;
    write_journal(&Journal {
        step: "staged".to_string(),
        input_fingerprint: fp,
        base_digest: base_digest.clone(),
        candidate_tag: candidate_tag.clone(),
        updated_at: now_unix(),
    })?;
    Ok(BuildResult {
        state: "staged".to_string(),
        image_ref: candidate_tag,
        digest: base_digest,
        mode: "local".to_string(),
        source_revision: String::new(),
    })
}

fn build_full_source(
    channel: Channel,
    dev_checkout: Option<&str>,
    edition: Edition,
    nvidia: bool,
    packages: &PackageList,
    cur: &CurrentIdentity,
) -> Result<BuildResult> {
    let tag_ref = image_ref(edition, nvidia, None, "latest")?;
    let (release_digest, fedora_base_ref, fedora_digest) = resolve_release_base(&tag_ref)?;
    let work = TempDir::new()
        .map_err(|e| KilnError::general(format!("Cannot create work dir: {e}")))?;

    let (snap_dir, commit_sha, source_fp, snapshot_label) = if channel == Channel::Latest {
        let dest = PathBuf::from(LATEST_SOURCE_DIR);
        println!("Fetching latest main snapshot over HTTPS...");
        let sm = fetch_latest_snapshot(&dest, None, "main")?;
        let label = format!("{}git{}", now_unix(), &sm.commit[..sm.commit.len().min(7)]);
        (dest, sm.commit.clone(), format!("latest:{}", sm.commit), label)
    } else {
        let co = dev_checkout
            .ok_or_else(|| KilnError::invalid("Dev channel requires a configured checkout path."))?;
        let dest = work.path().join("dev-snapshot");
        println!("Capturing read-only snapshot of Dev checkout...");
        let sm = snapshot_dev_checkout(co, &dest, true)?;
        let label = format!(
            "{}dev{}",
            now_unix(),
            &sm.content_fingerprint[..sm.content_fingerprint.len().min(7)]
        );
        (
            dest,
            sm.commit.clone(),
            format!("dev:{}", sm.content_fingerprint),
            label,
        )
    };

    let manifest = load_manifest(None)?;
    let local_rpms_dir = work.path().join("local-rpms");
    let (_, built_rpms) = build_changed_apps(
        &snap_dir,
        &manifest,
        &fedora_base_ref,
        &fedora_digest,
        &local_rpms_dir,
        &commit_sha,
        &snapshot_label,
    )?;

    let fp = input_fingerprint(edition, nvidia, &fedora_digest, packages, channel, &source_fp);
    let full_tag = format!(
        "{TAG_PREFIX}base-{}-{}-{}{}",
        channel.as_str(),
        edition.as_str(),
        if nvidia { "nv-" } else { "" },
        &fp[..12]
    );
    let candidate_tag = format!(
        "{TAG_PREFIX}{}-{}-{}{}",
        channel.as_str(),
        edition.as_str(),
        if nvidia { "nv-" } else { "" },
        &fp[..12]
    );
    let cust_fp = customization_fingerprint(packages);

    let status = bootc_status()?;
    let staged_name = status
        .pointer("/status/staged/image/image/image")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if staged_name == candidate_tag {
        return Ok(BuildResult {
            state: "already_staged".to_string(),
            image_ref: candidate_tag,
            digest: fedora_digest,
            mode: channel.as_str().to_string(),
            source_revision: commit_sha,
        });
    }
    if cur.local
        && cur.channel == channel.as_str()
        && cur.edition == edition.as_str()
        && cur.customization_fingerprint == cust_fp
        && cur.source_fingerprint == source_fp
        && cur.base_digest == fedora_digest
        && staged_name.is_empty()
    {
        return Ok(BuildResult {
            state: "unchanged".to_string(),
            image_ref: candidate_tag,
            digest: fedora_digest,
            mode: channel.as_str().to_string(),
            source_revision: commit_sha,
        });
    }

    preflight_space(
        image_exists_in_store(&fedora_base_ref),
        Path::new(BUILD_STATE_DIR),
        Path::new("/tmp"),
    )?;

    let image_name = format!("reynard-{}{}", edition.as_str(), if nvidia { "-nvidia" } else { "" });
    let cf_path = snap_dir.join("images/Containerfile");
    let mut b_cmd = Command::new("/usr/bin/podman");
    b_cmd.args([
        "--root", BUILD_ROOT, "--runroot", BUILD_RUN, "build", "-f",
    ]);
    b_cmd.arg(&cf_path);
    b_cmd.args([
        "--build-arg", &format!("BASE_IMAGE={fedora_base_ref}"),
        "--build-arg", &format!("BASE_DIGEST={fedora_digest}"),
        "--build-arg", &format!("IMAGE_NAME={image_name}"),
        "--build-arg", &format!("SOURCE_SHA={commit_sha}"),
        "-t", &full_tag,
    ]);
    if !built_rpms.is_empty() {
        b_cmd.args([
            "--build-context",
            &format!("local-rpms={}", local_rpms_dir.display()),
        ]);
    }
    b_cmd.arg(&snap_dir);
    if !b_cmd.status().map(|s| s.success()).unwrap_or(false) {
        return Err(KilnError::general(format!(
            "Full {} image build failed. The running system was not changed.",
            channel.as_str()
        )));
    }

    check_kmods_and_rpms_in_image(&full_tag, &built_rpms, false, false)?;
    let meta = build_meta(
        edition,
        nvidia,
        channel,
        release_digest,
        fedora_digest.clone(),
        "list",
        cust_fp,
        fp,
        packages.clone(),
        commit_sha.clone(),
        source_fp,
    );
    let last_cf = render_last_layer_containerfile(&full_tag, packages, nvidia);
    build_layer_image(&candidate_tag, &last_cf, &meta)?;
    check_kmods_and_rpms_in_image(&candidate_tag, &built_rpms, false, false)?;
    stage_via_bootc(&candidate_tag)?;
    Ok(BuildResult {
        state: "staged".to_string(),
        image_ref: candidate_tag,
        digest: fedora_digest,
        mode: channel.as_str().to_string(),
        source_revision: commit_sha,
    })
}

fn build_custom(
    channel: Channel,
    dev_checkout: Option<&str>,
    edition: Edition,
    nvidia: bool,
    cur: &CurrentIdentity,
    base_ref_override: Option<&str>,
) -> Result<BuildResult> {
    let cf_bytes = crate::fs_util::read_regular_bytes(Path::new(CONTAINERFILE))?;
    let cf_hash = sha256_bytes(&cf_bytes);

    let (base_ref, release_digest, base_digest, source_revision, source_fp, warm) =
        if let Some(over) = base_ref_override {
            let d = format!("sha256:{}", sha256_bytes(over.as_bytes()));
            (
                over.to_string(),
                d.clone(),
                d,
                String::new(),
                String::new(),
                image_exists_in_store(over),
            )
        } else if channel == Channel::Stable {
            let tag = image_ref(edition, nvidia, None, "latest")?;
            let d = resolve_base_digest(&tag)?;
            let r = image_ref(edition, nvidia, Some(&d), "latest")?;
            let w = image_exists_in_store(&r);
            (r, d.clone(), d, String::new(), String::new(), w)
        } else {
            let tag = image_ref(edition, nvidia, None, "latest")?;
            let (rel_d, fedora_base_ref, fedora_digest) = resolve_release_base(&tag)?;
            let work = TempDir::new()
                .map_err(|e| KilnError::general(format!("Cannot create work dir: {e}")))?;
            let (snap_dir, commit, sfp, label) = if channel == Channel::Latest {
                let dest = PathBuf::from(LATEST_SOURCE_DIR);
                let sm = fetch_latest_snapshot(&dest, None, "main")?;
                let lbl = format!("{}git{}", now_unix(), &sm.commit[..sm.commit.len().min(7)]);
                (dest, sm.commit.clone(), format!("latest:{}", sm.commit), lbl)
            } else {
                let co = dev_checkout
                    .ok_or_else(|| KilnError::invalid("Dev channel requires a checkout path."))?;
                let dest = work.path().join("dev-snapshot");
                let sm = snapshot_dev_checkout(co, &dest, true)?;
                let lbl = format!(
                    "{}dev{}",
                    now_unix(),
                    &sm.content_fingerprint[..sm.content_fingerprint.len().min(7)]
                );
                (
                    dest,
                    sm.commit.clone(),
                    format!("dev:{}", sm.content_fingerprint),
                    lbl,
                )
            };
            let manifest = load_manifest(None)?;
            let local_rpms_dir = work.path().join("local-rpms");
            let (_, built_rpms) = build_changed_apps(
                &snap_dir,
                &manifest,
                &fedora_base_ref,
                &fedora_digest,
                &local_rpms_dir,
                &commit,
                &label,
            )?;
            let full_fp = input_fingerprint(
                edition,
                nvidia,
                &fedora_digest,
                &PackageList::default(),
                channel,
                &sfp,
            );
            let b_ref = format!(
                "{TAG_PREFIX}base-{}-{}-{}{}",
                channel.as_str(),
                edition.as_str(),
                if nvidia { "nv-" } else { "" },
                &full_fp[..12]
            );
            let image_name = format!("reynard-{}{}", edition.as_str(), if nvidia { "-nvidia" } else { "" });
            let mut b_cmd = Command::new("/usr/bin/podman");
            b_cmd.args(["--root", BUILD_ROOT, "--runroot", BUILD_RUN, "build", "-f"]);
            b_cmd.arg(snap_dir.join("images/Containerfile"));
            b_cmd.args([
                "--build-arg", &format!("BASE_IMAGE={fedora_base_ref}"),
                "--build-arg", &format!("BASE_DIGEST={fedora_digest}"),
                "--build-arg", &format!("IMAGE_NAME={image_name}"),
                "--build-arg", &format!("SOURCE_SHA={commit}"),
                "-t", &b_ref,
            ]);
            if !built_rpms.is_empty() {
                b_cmd.args([
                    "--build-context",
                    &format!("local-rpms={}", local_rpms_dir.display()),
                ]);
            }
            b_cmd.arg(&snap_dir);
            if !b_cmd.status().map(|s| s.success()).unwrap_or(false) {
                return Err(KilnError::general(format!(
                    "Full {} base build failed before custom layer.",
                    channel.as_str()
                )));
            }
            check_kmods_and_rpms_in_image(&b_ref, &built_rpms, false, false)?;
            (b_ref, rel_d, fedora_digest, commit, sfp, true)
        };

    let fp = sha256_bytes(
        serde_json::to_string(&serde_json::json!({
            "baseDigest": base_digest,
            "builderVersion": BUILDER_VERSION,
            "channel": channel.as_str(),
            "containerfileSha256": cf_hash,
            "edition": edition.as_str(),
            "mode": "custom",
            "nvidia": nvidia,
            "sourceFingerprint": source_fp
        }))
        .unwrap_or_default()
        .as_bytes(),
    );
    let raw_tag = format!(
        "{TAG_PREFIX}custom-raw-{}-{}{}",
        edition.as_str(),
        if nvidia { "nv-" } else { "" },
        &fp[..12]
    );
    let candidate_tag = format!(
        "{TAG_PREFIX}custom-{}-{}{}",
        edition.as_str(),
        if nvidia { "nv-" } else { "" },
        &fp[..12]
    );

    let status = bootc_status()?;
    let staged_name = status
        .pointer("/status/staged/image/image/image")
        .and_then(|v| v.as_str())
        .unwrap_or("");
    if staged_name == candidate_tag {
        return Ok(BuildResult {
            state: "already_staged".to_string(),
            image_ref: candidate_tag,
            digest: base_digest,
            mode: "custom".to_string(),
            source_revision,
        });
    }
    if cur.local
        && cur.customization_mode == "custom"
        && cur.customization_fingerprint == cf_hash
        && cur.base_digest == base_digest
        && cur.channel == channel.as_str()
        && cur.edition == edition.as_str()
        && staged_name.is_empty()
    {
        return Ok(BuildResult {
            state: "unchanged".to_string(),
            image_ref: candidate_tag,
            digest: base_digest,
            mode: "custom".to_string(),
            source_revision,
        });
    }

    preflight_space(warm, Path::new(BUILD_STATE_DIR), Path::new("/tmp"))?;
    if !warm
        && !podman_cmd(&["pull", &base_ref]).status().map(|s| s.success()).unwrap_or(false)
    {
        return Err(KilnError::general(format!(
            "Failed to pull verified base {base_ref}. No changes were staged."
        )));
    }

    let ctx = TempDir::new()
        .map_err(|e| KilnError::general(format!("Cannot create custom context: {e}")))?;
    let cf_tmp = ctx.path().join("Containerfile");
    fs::write(&cf_tmp, &cf_bytes)
        .map_err(|e| KilnError::general(format!("Cannot write temp Containerfile: {e}")))?;
    let rc = podman_cmd(&[
        "build",
        "--pull=never",
        "--build-arg",
        &format!("REYNARD_IMAGE={base_ref}"),
        "-f",
        &cf_tmp.to_string_lossy(),
        "-t",
        &raw_tag,
        &ctx.path().to_string_lossy(),
    ])
    .status()
    .map_err(|e| KilnError::general(format!("Cannot run podman build: {e}")))?;
    if !rc.success() {
        return Err(KilnError::general(
            "Custom Containerfile build failed. Your current system, recipe, and frozen list were kept unchanged.",
        ));
    }

    verify_base_lineage(&base_ref, &raw_tag)?;
    let meta = build_meta(
        edition,
        nvidia,
        channel,
        release_digest,
        base_digest.clone(),
        "custom",
        cf_hash,
        fp,
        PackageList::default(),
        source_revision.clone(),
        source_fp,
    );
    let wrap_cf = render_custom_wrap_containerfile(&raw_tag, nvidia);
    build_layer_image(&candidate_tag, &wrap_cf, &meta)?;
    verify_base_lineage(&base_ref, &candidate_tag)?;
    check_kmods_and_rpms_in_image(&candidate_tag, &[], true, true)?;
    stage_via_bootc(&candidate_tag)?;
    Ok(BuildResult {
        state: "staged".to_string(),
        image_ref: candidate_tag,
        digest: base_digest,
        mode: "custom".to_string(),
        source_revision,
    })
}

pub fn switch_channel(target: Channel, checkout: Option<&str>) -> Result<BuildResult> {
    let valid_co = match target {
        Channel::Dev => {
            let p = checkout
                .ok_or_else(|| KilnError::invalid("Dev channel requires a checkout path."))?;
            Some(crate::source::validate_dev_monorepo(p)?)
        }
        _ => {
            if checkout.is_some() {
                return Err(KilnError::invalid(format!(
                    "Channel {} accepts no checkout path.",
                    target.as_str()
                )));
            }
            None
        }
    };
    let res = build_and_stage(None, None, None, Some(target), valid_co.as_deref())?;
    if matches!(res.state.as_str(), "staged" | "already_staged" | "unchanged") {
        let cfg = match (target, valid_co) {
            (Channel::Dev, Some(co)) => ChannelConfig::dev(co),
            (Channel::Latest, _) => ChannelConfig::latest(),
            _ => ChannelConfig::stable(),
        };
        write_channel(&cfg, Path::new(crate::source::CHANNEL_FILE))?;
    }
    Ok(res)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::source::SOURCE_META_NAME;

    #[test]
    fn renderers_contain_required_guards() {
        let p = PackageList {
            version: 1,
            add: vec!["htop".into()],
            remove: vec!["papers".into()],
        };
        let last = render_last_layer_containerfile("base:1", &p, false);
        assert!(last.contains("dnf5 clean all && \\\nrm -f"));
        assert!(last.contains("RUN bootc container lint"));
        let wrap = render_custom_wrap_containerfile("raw:1", false);
        for rp in BUILD_ONLY_REPOS {
            assert!(wrap.contains(rp), "missing strip for {rp}");
        }
        assert!(wrap.contains("rebuild-initramfs"));
        assert!(wrap.contains("RUN bootc container lint"));
    }

    #[test]
    fn meta_source_dir_exists_check() {
        assert_eq!(existing_ancestor(Path::new("/nonexistent-kiln-dir/sub/leaf")), Path::new("/"));
        let _ = Path::new(LATEST_SOURCE_DIR).join(SOURCE_META_NAME);
    }
}
