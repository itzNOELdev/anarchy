use crate::dev_path::{check_acl_no_nonadmin_write, check_ancestors, check_trusted_entry, load_admin_model, ADMIN_GROUP};
use crate::error::{KilnError, Result};
use crate::fs_util::{atomic_write_json, file_mode, has_control_chars, read_regular_string, sha256_bytes};
use rustix::process::geteuid;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::fs::{self, File};
use std::io::Read;
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::{Component, Path, PathBuf};
use std::process::Command;
use std::time::{SystemTime, UNIX_EPOCH};
use tempfile::TempDir;

pub const CHANNEL_FILE: &str = "/etc/reynard/channel";
pub const LATEST_SOURCE_DIR: &str = "/etc/reynard/source";
pub const DEFAULT_GIT_URL: &str = "https://github.com/reynard-linux/reynard.git";
pub const SOURCE_META_NAME: &str = ".reynard-source.json";

const REQUIRED_MONO_DIRS: &[&str] = &[
    "images",
    "packaging",
    "reynard",
    "reynard/bin",
    "reynard/default",
    "reynard/shell",
];
const REQUIRED_MONO_FILES: &[&str] = &[
    "images/Containerfile",
    "packaging/pins",
    "reynard/bin/reynard",
    "reynard/shell/shell.qml",
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ChannelConfig {
    pub version: u32,
    pub channel: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub checkout: Option<String>,
}

impl ChannelConfig {
    pub fn stable() -> Self {
        Self {
            version: 1,
            channel: "stable".to_string(),
            checkout: None,
        }
    }

    pub fn latest() -> Self {
        Self {
            version: 1,
            channel: "latest".to_string(),
            checkout: None,
        }
    }

    pub fn dev(checkout: impl Into<String>) -> Self {
        Self {
            version: 1,
            channel: "dev".to_string(),
            checkout: Some(checkout.into()),
        }
    }

    pub fn validate(self) -> Result<Self> {
        if self.version != 1 {
            return Err(KilnError::corrupt(format!(
                "Unsupported channel schema version: {}.",
                self.version
            )));
        }
        match self.channel.as_str() {
            "stable" | "latest" => {
                if self.checkout.is_some() {
                    return Err(KilnError::corrupt(
                        "Unexpected 'checkout' field for non-dev channel.",
                    ));
                }
                Ok(self)
            }
            "dev" => {
                let Some(ref checkout) = self.checkout else {
                    return Err(KilnError::corrupt(
                        "Dev channel requires an absolute 'checkout' path.",
                    ));
                };
                if !checkout.starts_with('/') || has_control_chars(checkout) {
                    return Err(KilnError::corrupt(
                        "Dev channel requires an absolute 'checkout' path without control characters.",
                    ));
                }
                Ok(self)
            }
            other => Err(KilnError::corrupt(format!(
                "Unknown channel '{other}'; expected one of: stable, latest, dev."
            ))),
        }
    }
}

pub fn effective_channel_path() -> PathBuf {
    if !geteuid().is_root()
        && let Some(p) = std::env::var_os("REYNARD_CHANNEL_FILE")
    {
        return PathBuf::from(p);
    }
    PathBuf::from(CHANNEL_FILE)
}

pub fn read_channel(path: &Path) -> Result<ChannelConfig> {
    if !path.exists() && path.symlink_metadata().is_err() {
        return Ok(ChannelConfig::stable());
    }
    let raw = read_regular_string(path).map_err(|e| {
        KilnError::corrupt(format!(
            "{e} Preserve it and fix or remove the file to return to Stable."
        ))
    })?;
    if raw.trim() == "stable" {
        return Ok(ChannelConfig::stable());
    }
    let parsed: ChannelConfig = serde_json::from_str(&raw).map_err(|e| {
        KilnError::corrupt(format!(
            "Malformed channel file {}: {e}. Its contents were left unchanged; repair it or remove it to return to Stable.",
            path.display()
        ))
    })?;
    parsed.validate().map_err(|e| {
        KilnError::corrupt(format!(
            "Invalid channel file {}: {e} Its contents were left unchanged.",
            path.display()
        ))
    })
}

pub fn write_channel(cfg: &ChannelConfig, path: &Path) -> Result<ChannelConfig> {
    let clean = cfg.clone().validate()?;
    atomic_write_json(path, &clean, 0o644)?;
    Ok(clean)
}

pub fn validate_monorepo_markers(root: &Path) -> Result<()> {
    for rel in REQUIRED_MONO_DIRS {
        let p = root.join(rel);
        let meta = fs::symlink_metadata(&p).map_err(|_| {
            KilnError::invalid(format!(
                "{} is not a complete Reynard monorepo (missing directory: {rel}).",
                root.display()
            ))
        })?;
        if meta.file_type().is_symlink() || !meta.file_type().is_dir() {
            return Err(KilnError::invalid(format!(
                "{} is not a complete Reynard monorepo (invalid directory: {rel}).",
                root.display()
            )));
        }
    }
    for rel in REQUIRED_MONO_FILES {
        let p = root.join(rel);
        let meta = fs::symlink_metadata(&p).map_err(|_| {
            KilnError::invalid(format!(
                "{} is not a complete Reynard monorepo (missing file: {rel}).",
                root.display()
            ))
        })?;
        if meta.file_type().is_symlink() || !meta.file_type().is_file() {
            return Err(KilnError::invalid(format!(
                "{} is not a complete Reynard monorepo (invalid file: {rel}).",
                root.display()
            )));
        }
    }
    Ok(())
}

pub fn validate_dev_monorepo(raw_path: &str) -> Result<String> {
    if raw_path.is_empty() || has_control_chars(raw_path) {
        return Err(KilnError::invalid(
            "Checkout path is empty or contains control characters.",
        ));
    }
    let canonical = fs::canonicalize(raw_path).map_err(|_| {
        KilnError::invalid(format!(
            "Checkout path does not exist or cannot be resolved: {raw_path}"
        ))
    })?;
    let canon_str = canonical.to_string_lossy().to_string();
    if has_control_chars(&canon_str) {
        return Err(KilnError::invalid(
            "Resolved checkout path contains control characters.",
        ));
    }
    if !canonical.is_dir() {
        return Err(KilnError::invalid(format!(
            "Checkout path is not a directory: {canon_str}"
        )));
    }
    validate_monorepo_markers(&canonical)?;

    let model = load_admin_model(ADMIN_GROUP);
    let check = (|| -> Result<()> {
        check_ancestors(&canonical, &model)?;
        for rel in REQUIRED_MONO_DIRS {
            check_trusted_entry(&canonical.join(rel), &model, true)?;
        }
        for rel in REQUIRED_MONO_FILES {
            check_trusted_entry(&canonical.join(rel), &model, false)?;
        }
        Ok(())
    })();
    check.map_err(|e| KilnError::permission(format!("Untrusted Dev checkout: {e}")))?;
    Ok(canon_str)
}

fn check_rel_path_safe(rel: &str) -> Result<()> {
    if rel.is_empty() || rel.contains('\0') || rel.starts_with('/') {
        return Err(KilnError::invalid(format!(
            "Unsafe relative path in checkout: {rel}"
        )));
    }
    for part in rel.split('/') {
        if part.is_empty() || part == "." || part == ".." {
            return Err(KilnError::invalid(format!(
                "Path traversal component rejected: {rel}"
            )));
        }
    }
    Ok(())
}

fn symlink_escapes_root(rel: &str, target: &str) -> bool {
    if target.contains('\0') || target.starts_with('/') {
        return true;
    }
    let parent = Path::new(rel).parent().unwrap_or_else(|| Path::new(""));
    let mut depth: isize = 0;
    for c in parent.components() {
        if matches!(c, Component::Normal(_)) {
            depth += 1;
        }
    }
    for c in Path::new(target).components() {
        match c {
            Component::ParentDir => {
                depth -= 1;
                if depth < 0 {
                    return true;
                }
            }
            Component::Normal(_) => depth += 1,
            Component::RootDir | Component::Prefix(_) => return true,
            Component::CurDir => {}
        }
    }
    false
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum StatSig {
    Symlink { dev: u64, ino: u64, target: String },
    File { dev: u64, ino: u64, size: u64, mtime_sec: i64, mtime_nsec: i64, mode: u32 },
    Other,
}

fn stat_signature(path: &Path) -> Result<StatSig> {
    let meta = fs::symlink_metadata(path)
        .map_err(|e| KilnError::general(format!("Cannot stat {}: {e}", path.display())))?;
    let ft = meta.file_type();
    if ft.is_symlink() {
        let target = fs::read_link(path)
            .map_err(|e| KilnError::general(format!("Cannot readlink {}: {e}", path.display())))?;
        Ok(StatSig::Symlink {
            dev: meta.dev(),
            ino: meta.ino(),
            target: target.to_string_lossy().to_string(),
        })
    } else if ft.is_file() {
        Ok(StatSig::File {
            dev: meta.dev(),
            ino: meta.ino(),
            size: meta.size(),
            mtime_sec: meta.mtime(),
            mtime_nsec: meta.mtime_nsec(),
            mode: file_mode(&meta),
        })
    } else {
        Ok(StatSig::Other)
    }
}

fn list_checkout_files(repo: &Path) -> Result<Vec<String>> {
    if !repo.join(".git").exists() {
        return Err(KilnError::invalid(format!(
            "{} is not a git repository (.git missing).",
            repo.display()
        )));
    }
    let path_env = std::env::var("PATH").unwrap_or_else(|_| "/usr/bin:/bin".to_string());
    let out = Command::new("git")
        .env_clear()
        .env("PATH", path_env)
        .env("GIT_OPTIONAL_LOCKS", "0")
        .env("LC_ALL", "C")
        .args([
            "-c",
            "core.hooksPath=/dev/null",
            "-c",
            "safe.directory=*",
            "--no-optional-locks",
            "-C",
        ])
        .arg(repo)
        .args(["ls-files", "-z", "--cached", "--others", "--exclude-standard"])
        .output()
        .map_err(|e| KilnError::general(format!("Cannot run git ls-files: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::general(format!(
            "Cannot list files in {}: {}",
            repo.display(),
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    let mut set = std::collections::BTreeSet::new();
    for raw in out.stdout.split(|&b| b == 0) {
        if raw.is_empty() {
            continue;
        }
        let s = std::str::from_utf8(raw).map_err(|_| {
            KilnError::invalid("Checkout contains a non-UTF-8 path, which is unsupported.")
        })?;
        set.insert(s.to_string());
    }
    Ok(set.into_iter().collect())
}

fn read_git_head_readonly(repo: &Path) -> String {
    let path_env = std::env::var("PATH").unwrap_or_else(|_| "/usr/bin:/bin".to_string());
    Command::new("git")
        .env_clear()
        .env("PATH", path_env)
        .env("GIT_OPTIONAL_LOCKS", "0")
        .args([
            "-c",
            "core.hooksPath=/dev/null",
            "-c",
            "safe.directory=*",
            "--no-optional-locks",
            "-C",
        ])
        .arg(repo)
        .args(["rev-parse", "HEAD"])
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_string())
        .unwrap_or_else(|| "unknown".to_string())
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SourceMeta {
    pub version: u32,
    pub channel: String,
    pub commit: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub branch: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub content_fingerprint: String,
    #[serde(default)]
    pub file_count: usize,
    pub timestamp: u64,
}

fn now_unix() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

pub fn snapshot_dev_checkout(raw_path: &str, dest_dir: &Path, validate_trust: bool) -> Result<SourceMeta> {
    let repo = if validate_trust {
        PathBuf::from(validate_dev_monorepo(raw_path)?)
    } else {
        let p = fs::canonicalize(raw_path).map_err(|e| {
            KilnError::invalid(format!("Cannot resolve {raw_path}: {e}"))
        })?;
        validate_monorepo_markers(&p)?;
        p
    };
    if dest_dir.exists() || dest_dir.symlink_metadata().is_ok() {
        return Err(KilnError::invalid(format!(
            "Snapshot destination already exists: {}",
            dest_dir.display()
        )));
    }
    fs::create_dir_all(dest_dir)
        .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", dest_dir.display())))?;
    let _ = fs::set_permissions(dest_dir, fs::Permissions::from_mode(0o700));

    let model = load_admin_model(ADMIN_GROUP);
    let result = (|| -> Result<SourceMeta> {
        let before_files = list_checkout_files(&repo)?;
        let mut before_sigs: BTreeMap<String, StatSig> = BTreeMap::new();
        let mut hasher = Sha256::new();
        let mut copied = 0usize;

        for rel in &before_files {
            check_rel_path_safe(rel)?;
            let src = repo.join(rel);
            let meta = match fs::symlink_metadata(&src) {
                Ok(m) => m,
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue, // deleted in working tree
                Err(e) => {
                    return Err(KilnError::general(format!(
                        "Cannot inspect {}: {e}",
                        src.display()
                    )));
                }
            };
            // Ensure no parent directory inside repo is a symlink.
            let mut cur = repo.clone();
            let parts: Vec<&str> = rel.split('/').collect();
            for part in &parts[..parts.len() - 1] {
                cur.push(part);
                if fs::symlink_metadata(&cur)
                    .map(|m| m.file_type().is_symlink())
                    .unwrap_or(false)
                {
                    return Err(KilnError::permission(format!(
                        "Refusing symlinked directory inside checkout: {}",
                        cur.display()
                    )));
                }
            }
            if validate_trust && !meta.file_type().is_symlink() {
                if !model.admins.contains(&meta.uid()) {
                    return Err(KilnError::permission(format!(
                        "Untrusted file owner in Dev checkout: {} (UID {})",
                        src.display(),
                        meta.uid()
                    )));
                }
                let mode = file_mode(&meta);
                if mode & 0o002 != 0 {
                    return Err(KilnError::permission(format!(
                        "World-writable file in Dev checkout: {}",
                        src.display()
                    )));
                }
                if mode & 0o020 != 0 {
                    let members = model.group_members.get(&meta.gid());
                    if members.is_none_or(|m| m.is_empty() || m.iter().any(|u| !model.admins.contains(u))) {
                        return Err(KilnError::permission(format!(
                            "Non-admin group-writable file in Dev checkout: {}",
                            src.display()
                        )));
                    }
                }
                check_acl_no_nonadmin_write(&src, &model)?;
            }

            let sig = stat_signature(&src)?;
            before_sigs.insert(rel.clone(), sig.clone());
            let dst = dest_dir.join(rel);
            if let Some(p) = dst.parent() {
                fs::create_dir_all(p)
                    .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", p.display())))?;
            }
            match sig {
                StatSig::Symlink { ref target, .. } => {
                    if symlink_escapes_root(rel, target) {
                        return Err(KilnError::permission(format!(
                            "Refusing symlink escaping checkout root: {rel} -> {target}"
                        )));
                    }
                    std::os::unix::fs::symlink(target, &dst).map_err(|e| {
                        KilnError::general(format!("Cannot create symlink {}: {e}", dst.display()))
                    })?;
                    hasher.update(format!("L\0{rel}\0{target}\0").as_bytes());
                }
                StatSig::File { mode, .. } => {
                    fs::copy(&src, &dst).map_err(|e| {
                        KilnError::general(format!("Cannot copy {}: {e}", src.display()))
                    })?;
                    fs::set_permissions(&dst, fs::Permissions::from_mode(mode)).map_err(|e| {
                        KilnError::general(format!("Cannot chmod {}: {e}", dst.display()))
                    })?;
                    let mut fh = File::open(&dst).map_err(|e| {
                        KilnError::general(format!("Cannot read copied {}: {e}", dst.display()))
                    })?;
                    let mut file_h = Sha256::new();
                    let mut buf = [0u8; 65_536];
                    loop {
                        let n = fh.read(&mut buf).map_err(|e| {
                            KilnError::general(format!("Cannot hash {}: {e}", dst.display()))
                        })?;
                        if n == 0 {
                            break;
                        }
                        file_h.update(&buf[..n]);
                    }
                    let fh_hex = hex::encode(file_h.finalize());
                    hasher.update(format!("F\0{rel}\0{mode:o}\0{fh_hex}\0").as_bytes());
                }
                StatSig::Other => {
                    return Err(KilnError::invalid(format!(
                        "Refusing non-regular file in Dev checkout: {}",
                        src.display()
                    )));
                }
            }
            copied += 1;
        }

        let after_files = list_checkout_files(&repo)?;
        if after_files != before_files {
            return Err(KilnError::conflict(
                "Dev checkout file list changed during snapshot capture. Retry after edits settle.",
            ));
        }
        for (rel, sig) in &before_sigs {
            let src = repo.join(rel);
            let now_sig = stat_signature(&src).map_err(|_| {
                KilnError::conflict(format!(
                    "Dev checkout file disappeared during snapshot capture: {rel}"
                ))
            })?;
            if &now_sig != sig {
                return Err(KilnError::conflict(format!(
                    "Dev checkout file changed during snapshot capture: {rel}"
                )));
            }
        }

        let meta = SourceMeta {
            version: 1,
            channel: "dev".to_string(),
            commit: read_git_head_readonly(&repo),
            branch: String::new(),
            content_fingerprint: hex::encode(hasher.finalize()),
            file_count: copied,
            timestamp: now_unix(),
        };
        let meta_bytes = serde_json::to_vec_pretty(&meta).unwrap_or_default();
        fs::write(dest_dir.join(SOURCE_META_NAME), [meta_bytes, b"\n".to_vec()].concat())
            .map_err(|e| KilnError::general(format!("Cannot write snapshot metadata: {e}")))?;
        Ok(meta)
    })();

    if result.is_err() {
        let _ = fs::remove_dir_all(dest_dir);
    }
    result
}

pub fn fetch_latest_snapshot(dest_dir: &Path, git_url: Option<&str>, branch: &str) -> Result<SourceMeta> {
    let env_url = std::env::var("REYNARD_LATEST_GIT_URL").ok();
    let url = git_url
        .or(env_url.as_deref())
        .unwrap_or(DEFAULT_GIT_URL);
    let allow_file = std::env::var("REYNARD_ALLOW_FILE_GIT").as_deref() == Ok("1");
    if !(url.starts_with("https://") || (allow_file && url.starts_with("file://"))) {
        return Err(KilnError::invalid(format!(
            "Latest source URL must use HTTPS: {url}"
        )));
    }
    if dest_dir.symlink_metadata().map(|m| m.file_type().is_symlink()).unwrap_or(false) {
        return Err(KilnError::corrupt(format!(
            "Refusing symlinked source directory: {}",
            dest_dir.display()
        )));
    }
    let parent = dest_dir
        .parent()
        .ok_or_else(|| KilnError::invalid("Source directory has no parent."))?;
    fs::create_dir_all(parent)
        .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", parent.display())))?;

    let tmp = TempDir::new_in(parent)
        .map_err(|e| KilnError::general(format!("Cannot create temp dir: {e}")))?;
    let tmp_path = tmp.keep();
    let _ = fs::set_permissions(&tmp_path, fs::Permissions::from_mode(0o700));

    let res = (|| -> Result<SourceMeta> {
        let clone = Command::new("git")
            .args([
                "-c",
                "core.hooksPath=/dev/null",
                "clone",
                "--depth",
                "1",
                "--branch",
                branch,
                "--single-branch",
                url,
            ])
            .arg(&tmp_path)
            .output()
            .map_err(|e| KilnError::network(format!("Cannot run git clone: {e}")))?;
        if !clone.status.success() {
            return Err(KilnError::network(format!(
                "Failed to fetch Latest from {url}: {}",
                String::from_utf8_lossy(&clone.stderr).trim()
            )));
        }
        let head = Command::new("git")
            .arg("-C")
            .arg(&tmp_path)
            .args(["rev-parse", "HEAD"])
            .output()
            .map_err(|e| KilnError::general(format!("Cannot read fetched commit: {e}")))?;
        if !head.status.success() {
            return Err(KilnError::general("Could not read fetched commit SHA from Latest snapshot."));
        }
        let commit = String::from_utf8_lossy(&head.stdout).trim().to_string();
        validate_monorepo_markers(&tmp_path)?;
        fs::remove_dir_all(tmp_path.join(".git"))
            .map_err(|e| KilnError::general(format!("Cannot remove .git from snapshot: {e}")))?;

        let meta = SourceMeta {
            version: 1,
            channel: "latest".to_string(),
            commit,
            branch: branch.to_string(),
            content_fingerprint: sha256_bytes(b"latest"),
            file_count: 0,
            timestamp: now_unix(),
        };
        let meta_bytes = serde_json::to_vec_pretty(&meta).unwrap_or_default();
        fs::write(tmp_path.join(SOURCE_META_NAME), [meta_bytes, b"\n".to_vec()].concat())
            .map_err(|e| KilnError::general(format!("Cannot write source metadata: {e}")))?;
        let _ = fs::set_permissions(&tmp_path, fs::Permissions::from_mode(0o755));

        let backup = parent.join(format!(".source-old-{}", std::process::id()));
        if backup.exists() {
            let _ = fs::remove_dir_all(&backup);
        }
        let had_old = dest_dir.exists();
        if had_old {
            fs::rename(dest_dir, &backup).map_err(|e| {
                KilnError::general(format!("Cannot move aside old snapshot: {e}"))
            })?;
        }
        if let Err(e) = fs::rename(&tmp_path, dest_dir) {
            if had_old {
                let _ = fs::rename(&backup, dest_dir);
            }
            return Err(KilnError::general(format!(
                "Cannot install new snapshot at {}: {e}",
                dest_dir.display()
            )));
        }
        if had_old {
            let _ = fs::remove_dir_all(&backup);
        }
        Ok(meta)
    })();

    if res.is_err() && tmp_path.exists() {
        let _ = fs::remove_dir_all(&tmp_path);
    }
    res
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn channel_config_validation_and_legacy_stable() {
        let tmp = TempDir::new().unwrap();
        let ch = tmp.path().join("channel");

        // Absent defaults to stable.
        assert_eq!(read_channel(&ch).unwrap(), ChannelConfig::stable());

        // Legacy exact "stable".
        fs::write(&ch, "stable\n").unwrap();
        assert_eq!(read_channel(&ch).unwrap(), ChannelConfig::stable());

        // Valid JSON roundtrip.
        write_channel(&ChannelConfig::latest(), &ch).unwrap();
        assert_eq!(read_channel(&ch).unwrap(), ChannelConfig::latest());

        write_channel(&ChannelConfig::dev("/home/alice/anarchy"), &ch).unwrap();
        assert_eq!(
            read_channel(&ch).unwrap(),
            ChannelConfig::dev("/home/alice/anarchy")
        );

        // Corrupt/unknown fields preserved untouched.
        for raw in [
            "{\"version\":2,\"channel\":\"stable\"}",
            "{\"version\":1,\"channel\":\"stable\",\"checkout\":\"/x\"}",
            "{\"version\":1,\"channel\":\"dev\"}",
            "{\"version\":1,\"channel\":\"dev\",\"checkout\":\"relative\"}",
            "{\"version\":1,\"channel\":\"nightly\"}",
            "latest\n",
        ] {
            fs::write(&ch, raw).unwrap();
            assert!(read_channel(&ch).is_err(), "should reject {raw}");
            assert_eq!(fs::read_to_string(&ch).unwrap(), raw);
        }
    }

    #[test]
    fn snapshot_dev_captures_dirty_and_refuses_symlink_escape() {
        let tmp = TempDir::new().unwrap();
        let repo = tmp.path().join("repo");
        for d in ["images", "packaging", "reynard/bin", "reynard/default", "reynard/shell"] {
            fs::create_dir_all(repo.join(d)).unwrap();
        }
        fs::write(repo.join("images/Containerfile"), "FROM scratch\n").unwrap();
        fs::write(repo.join("packaging/pins"), "").unwrap();
        fs::write(repo.join("reynard/bin/reynard"), "#!/bin/bash\n").unwrap();
        fs::write(repo.join("reynard/shell/shell.qml"), "").unwrap();
        fs::write(repo.join("reynard/default/marker"), "v1\n").unwrap();

        let git = |args: &[&str]| {
            let out = Command::new("git")
                .args(["-C", repo.to_str().unwrap()])
                .args(args)
                .output()
                .unwrap();
            assert!(out.status.success(), "git {:?} failed: {}", args, String::from_utf8_lossy(&out.stderr));
        };
        git(&["init", "-b", "main"]);
        git(&["config", "user.email", "test@example.com"]);
        git(&["config", "user.name", "Test"]);
        git(&["add", "."]);
        git(&["commit", "-m", "init"]);

        // Dirty modification + untracked file.
        fs::write(repo.join("reynard/default/marker"), "v2-dirty\n").unwrap();
        fs::write(repo.join("reynard/default/untracked"), "hello\n").unwrap();

        let snap = tmp.path().join("snap");
        let meta = snapshot_dev_checkout(repo.to_str().unwrap(), &snap, false).unwrap();
        assert_eq!(meta.channel, "dev");
        assert_eq!(fs::read_to_string(snap.join("reynard/default/marker")).unwrap(), "v2-dirty\n");
        assert_eq!(fs::read_to_string(snap.join("reynard/default/untracked")).unwrap(), "hello\n");
        assert!(!snap.join(".git").exists());

        // Symlink escaping checkout must be refused.
        let outside = tmp.path().join("outside-secret");
        fs::write(&outside, "secret").unwrap();
        std::os::unix::fs::symlink(&outside, repo.join("reynard/default/escape")).unwrap();
        let snap2 = tmp.path().join("snap2");
        assert!(snapshot_dev_checkout(repo.to_str().unwrap(), &snap2, false).is_err());
    }
}
