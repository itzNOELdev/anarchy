use crate::error::{KilnError, Result};
use crate::fs_util::{atomic_write_bytes, ensure_dir, file_mode, has_control_chars};
use rustix::process::getuid;
use serde::Serialize;
use std::collections::{HashMap, HashSet};
use std::fs;
use std::os::unix::fs::MetadataExt;
use std::path::Path;
use std::process::Command;

pub const DEFAULT_TARGET: &str = "/usr/share/reynard";
pub const RUN_DEV_DIR: &str = "/run/reynard/dev";
pub const ETC_DEV_DIR: &str = "/etc/reynard/dev";
pub const LEGACY_CONF: &str = "/etc/reynard.conf";
pub const LEGACY_SUDOERS: &str = "/etc/sudoers.d/reynard-dev-path";
pub const ADMIN_GROUP: &str = "wheel";
const REQUIRED_DIRS: &[&str] = &["bin", "default", "shell"];
const REQUIRED_FILES: &[&str] = &["bin/reynard", "shell/shell.qml"];

#[derive(Debug, Clone)]
pub struct AdminModel {
    pub admins: HashSet<u32>,
    pub group_members: HashMap<u32, HashSet<u32>>,
    pub user_uids: HashMap<String, u32>,
    pub group_gids: HashMap<String, u32>,
}

/// Pure-Rust /etc/passwd + /etc/group parser (zero unsafe libc calls).
pub fn load_admin_model(group_name: &str) -> AdminModel {
    let mut user_uids: HashMap<String, u32> = HashMap::new();
    let mut user_primary_gid: HashMap<u32, u32> = HashMap::new();
    if let Ok(passwd) = fs::read_to_string("/etc/passwd") {
        for line in passwd.lines() {
            let parts: Vec<&str> = line.split(':').collect();
            if parts.len() >= 4
                && let (Ok(uid), Ok(gid)) = (parts[2].parse::<u32>(), parts[3].parse::<u32>())
            {
                user_uids.insert(parts[0].to_string(), uid);
                user_primary_gid.insert(uid, gid);
            }
        }
    }

    let mut group_gids: HashMap<String, u32> = HashMap::new();
    let mut group_members: HashMap<u32, HashSet<u32>> = HashMap::new();
    let mut admin_gid: Option<u32> = None;

    if let Ok(groups) = fs::read_to_string("/etc/group") {
        for line in groups.lines() {
            let parts: Vec<&str> = line.split(':').collect();
            if parts.len() >= 4
                && let Ok(gid) = parts[2].parse::<u32>()
            {
                group_gids.insert(parts[0].to_string(), gid);
                if parts[0] == group_name {
                    admin_gid = Some(gid);
                }
                let members = group_members.entry(gid).or_default();
                for name in parts[3].split(',').filter(|s| !s.is_empty()) {
                    if let Some(&uid) = user_uids.get(name) {
                        members.insert(uid);
                    }
                }
            }
        }
    }

    for (&uid, &gid) in &user_primary_gid {
        group_members.entry(gid).or_default().insert(uid);
    }

    let mut admins: HashSet<u32> = HashSet::from([0]);
    if let Some(gid) = admin_gid
        && let Some(members) = group_members.get(&gid)
    {
        admins.extend(members.iter().copied());
    }

    AdminModel {
        admins,
        group_members,
        user_uids,
        group_gids,
    }
}

pub fn user_is_admin(uid: u32, model: &AdminModel) -> bool {
    model.admins.contains(&uid)
}

pub fn check_acl_no_nonadmin_write(path: &Path, model: &AdminModel) -> Result<()> {
    let Ok(out) = Command::new("/usr/bin/getfacl")
        .args(["-cpn", "--"])
        .arg(path)
        .output()
    else {
        return Ok(());
    };
    if !out.status.success() {
        return Ok(());
    }
    let text = String::from_utf8_lossy(&out.stdout);
    for raw in text.lines() {
        let line = raw.trim();
        if line.is_empty() || line.starts_with('#') || line.starts_with("default:") {
            continue;
        }
        let mut parts = line.split(':');
        let (Some(kind), Some(qual), Some(perms)) = (parts.next(), parts.next(), parts.next()) else {
            continue;
        };
        if !perms.contains('w') {
            continue;
        }
        match kind {
            "other" => {
                return Err(KilnError::permission(format!(
                    "Other users can write to {} (ACL: {line}).",
                    path.display()
                )));
            }
            "user" if !qual.is_empty() => {
                let uid = qual
                    .parse::<u32>()
                    .ok()
                    .or_else(|| model.user_uids.get(qual).copied())
                    .ok_or_else(|| {
                        KilnError::permission(format!(
                            "Unknown ACL user on {}: {qual}",
                            path.display()
                        ))
                    })?;
                if !model.admins.contains(&uid) {
                    return Err(KilnError::permission(format!(
                        "Non-administrator UID {uid} can write to {} (ACL: {line}).",
                        path.display()
                    )));
                }
            }
            "group" if !qual.is_empty() => {
                let gid = qual
                    .parse::<u32>()
                    .ok()
                    .or_else(|| model.group_gids.get(qual).copied())
                    .ok_or_else(|| {
                        KilnError::permission(format!(
                            "Unknown ACL group on {}: {qual}",
                            path.display()
                        ))
                    })?;
                let members = model.group_members.get(&gid);
                if members.is_none_or(|m| m.is_empty() || m.iter().any(|u| !model.admins.contains(u)))
                {
                    return Err(KilnError::permission(format!(
                        "Group {gid} with non-administrator access can write to {} (ACL: {line}).",
                        path.display()
                    )));
                }
            }
            _ => {}
        }
    }
    Ok(())
}

pub fn check_trusted_entry(path: &Path, model: &AdminModel, expect_dir: bool) -> Result<()> {
    let meta = fs::symlink_metadata(path).map_err(|e| {
        KilnError::permission(format!("Required path is missing or unreadable: {} ({e})", path.display()))
    })?;
    if meta.file_type().is_symlink() {
        return Err(KilnError::permission(format!(
            "Refusing symlink inside trusted path: {}",
            path.display()
        )));
    }
    if expect_dir && !meta.file_type().is_dir() {
        return Err(KilnError::permission(format!(
            "Expected a directory at {}",
            path.display()
        )));
    }
    if !expect_dir && !meta.file_type().is_file() {
        return Err(KilnError::permission(format!(
            "Expected a regular file at {}",
            path.display()
        )));
    }
    if !model.admins.contains(&meta.uid()) {
        return Err(KilnError::permission(format!(
            "{} is owned by UID {}, not an administrator.",
            path.display(),
            meta.uid()
        )));
    }
    let mode = file_mode(&meta);
    if mode & 0o002 != 0 {
        return Err(KilnError::permission(format!(
            "{} is writable by other users (mode {:o}).",
            path.display(),
            mode
        )));
    }
    if mode & 0o020 != 0 {
        let members = model.group_members.get(&meta.gid());
        if members.is_none_or(|m| m.is_empty() || m.iter().any(|u| !model.admins.contains(u))) {
            return Err(KilnError::permission(format!(
                "{} is writable by group {}, which is not restricted to administrators (mode {:o}).",
                path.display(),
                meta.gid(),
                mode
            )));
        }
    }
    check_acl_no_nonadmin_write(path, model)
}

pub fn check_ancestors(target: &Path, model: &AdminModel) -> Result<()> {
    let mut cur = target;
    loop {
        check_trusted_entry(cur, model, true)?;
        match cur.parent() {
            Some(p) if p != cur => cur = p,
            _ => break,
        }
    }
    Ok(())
}

fn looks_like_desktop(path: &Path) -> bool {
    REQUIRED_DIRS.iter().all(|d| path.join(d).is_dir())
        && REQUIRED_FILES.iter().all(|f| path.join(f).is_file())
}

pub fn validate_checkout(raw_path: &str, group_name: &str) -> Result<String> {
    if raw_path.is_empty() || has_control_chars(raw_path) {
        return Err(KilnError::invalid(
            "Checkout path is empty or contains control characters.",
        ));
    }
    let canonical = fs::canonicalize(raw_path).map_err(|_| {
        KilnError::invalid(format!(
            "Path does not exist or cannot be resolved: {raw_path}"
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
            "Path is not a directory: {canon_str}"
        )));
    }
    let nested = canonical.join("reynard");
    let desktop = if nested.is_dir() && looks_like_desktop(&nested) {
        let d = fs::canonicalize(&nested).map_err(|e| {
            KilnError::invalid(format!("Cannot resolve {}: {e}", nested.display()))
        })?;
        if d != nested {
            return Err(KilnError::permission(format!(
                "Refusing symlinked desktop directory: {} -> {}",
                nested.display(),
                d.display()
            )));
        }
        d
    } else if looks_like_desktop(&canonical) {
        canonical
    } else {
        return Err(KilnError::invalid(format!(
            "{canon_str} is not a Reynard checkout or desktop directory."
        )));
    };

    let model = load_admin_model(group_name);
    check_ancestors(&desktop, &model)?;
    for rel in REQUIRED_DIRS {
        check_trusted_entry(&desktop.join(rel), &model, true)?;
    }
    for rel in REQUIRED_FILES {
        check_trusted_entry(&desktop.join(rel), &model, false)?;
    }
    Ok(desktop.to_string_lossy().to_string())
}

fn read_pointer_raw(path: &Path) -> (Option<String>, Option<String>) {
    let meta = match fs::symlink_metadata(path) {
        Ok(m) => m,
        Err(_) => return (None, None),
    };
    if meta.file_type().is_symlink() || !meta.file_type().is_file() {
        return (None, Some(format!("{} is not a regular file", path.display())));
    }
    if meta.uid() != 0 || (file_mode(&meta) & 0o022) != 0 {
        return (
            None,
            Some(format!(
                "{} must be root-owned and not writable by others",
                path.display()
            )),
        );
    }
    match fs::read_to_string(path) {
        Ok(raw) => {
            let trimmed = raw.trim().to_string();
            if trimmed.is_empty() || has_control_chars(&trimmed) {
                (None, Some(format!("{} is empty or invalid", path.display())))
            } else {
                (Some(trimmed), None)
            }
        }
        Err(e) => (None, Some(format!("Cannot read {}: {e}", path.display()))),
    }
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DevStatus {
    pub uid: u32,
    pub try_path: Option<String>,
    pub try_valid: bool,
    pub link_path: Option<String>,
    pub link_valid: bool,
    pub next_kind: String,
    pub next_path: String,
    pub warnings: Vec<String>,
    pub legacy_present: bool,
    pub legacy_path: Option<String>,
    pub legacy_error: Option<String>,
    pub legacy_sudoers_present: bool,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MigrateResult {
    pub migrated_to: String,
    pub backup: String,
}

pub fn dev_status(uid: u32, run_dir: &Path, etc_dir: &Path, group_name: &str) -> DevStatus {
    let mut warnings = Vec::new();
    let (try_raw, try_err) = read_pointer_raw(&run_dir.join(uid.to_string()));
    if let Some(e) = try_err {
        warnings.push(format!("try ignored: {e}"));
    }
    let (link_raw, link_err) = read_pointer_raw(&etc_dir.join(uid.to_string()));
    if let Some(e) = link_err {
        warnings.push(format!("link ignored: {e}"));
    }

    let validate_opt = |label: &str, raw: &Option<String>, warns: &mut Vec<String>| -> Option<String> {
        let p = raw.as_deref()?;
        match validate_checkout(p, group_name) {
            Ok(valid) => Some(valid),
            Err(e) => {
                warns.push(format!("{label} ignored: {p}: {e}"));
                None
            }
        }
    };

    let try_valid = validate_opt("try", &try_raw, &mut warnings);
    let link_valid = validate_opt("link", &link_raw, &mut warnings);
    let (next_kind, next_path) = if let Some(ref p) = try_valid {
        ("try".to_string(), p.clone())
    } else if let Some(ref p) = link_valid {
        ("link".to_string(), p.clone())
    } else {
        ("installed".to_string(), DEFAULT_TARGET.to_string())
    };

    let legacy_conf = Path::new(LEGACY_CONF);
    let legacy_sudoers = Path::new(LEGACY_SUDOERS);
    let (legacy_path, legacy_error) = parse_legacy_reynard_conf(legacy_conf);
    let legacy_present = fs::symlink_metadata(legacy_conf).is_ok();
    let legacy_sudoers_present = fs::symlink_metadata(legacy_sudoers).is_ok();

    DevStatus {
        uid,
        try_path: try_raw,
        try_valid: try_valid.is_some(),
        link_path: link_raw,
        link_valid: link_valid.is_some(),
        next_kind,
        next_path,
        warnings,
        legacy_present,
        legacy_path,
        legacy_error,
        legacy_sudoers_present,
    }
}

pub fn set_pointer(mode: &str, uid: u32, raw_path: &str, run_dir: &Path, etc_dir: &Path, group_name: &str) -> Result<String> {
    let model = load_admin_model(group_name);
    if uid != 0 && !user_is_admin(uid, &model) {
        return Err(KilnError::permission(
            "Only administrators may set a desktop checkout override.",
        ));
    }
    let valid = validate_checkout(raw_path, group_name)?;
    let dir = match mode {
        "try" => run_dir,
        "link" => etc_dir,
        other => return Err(KilnError::invalid(format!("Unknown dev pointer mode: {other}"))),
    };
    ensure_dir(dir, 0o755, true)?;
    let pointer = dir.join(uid.to_string());
    atomic_write_bytes(&pointer, format!("{valid}\n").as_bytes(), 0o644)?;
    Ok(valid)
}

fn remove_if_exists(path: &Path) -> Result<()> {
    match fs::remove_file(path) {
        Ok(()) => Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(e) => Err(KilnError::general(format!(
            "Cannot remove {}: {e}",
            path.display()
        ))),
    }
}

pub fn unlink_pointers(uid: u32, run_dir: &Path, etc_dir: &Path, legacy_sudoers: Option<&Path>) -> Result<()> {
    for dir in [run_dir, etc_dir] {
        remove_if_exists(&dir.join(uid.to_string()))?;
    }
    if let Some(sudoers) = legacy_sudoers {
        remove_if_exists(sudoers)?;
    }
    Ok(())
}

pub fn migrate_legacy(
    uid: u32,
    etc_dir: &Path,
    legacy_conf: &Path,
    legacy_sudoers: &Path,
    group_name: &str,
) -> Result<MigrateResult> {
    let model = load_admin_model(group_name);
    if uid != 0 && !user_is_admin(uid, &model) {
        return Err(KilnError::permission(
            "Only administrators can manage desktop checkout links.",
        ));
    }
    let (val, err) = parse_legacy_reynard_conf(legacy_conf);
    if let Some(e) = err {
        return Err(KilnError::invalid(format!(
            "Cannot migrate legacy {}: {e}",
            legacy_conf.display()
        )));
    }
    if fs::symlink_metadata(legacy_conf).is_err() {
        return Err(KilnError::invalid(format!(
            "No legacy {} found.",
            legacy_conf.display()
        )));
    }
    let ts = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let backup = legacy_conf.with_file_name(format!("reynard.conf.bak.{ts}"));
    let migrated_to = if let Some(ref raw_val) = val
        && raw_val != DEFAULT_TARGET
    {
        let validated = validate_checkout(raw_val, group_name)?;
        let owner_uid = fs::metadata(&validated)
            .map_err(|e| KilnError::general(format!("Cannot stat {validated}: {e}")))?
            .uid();
        if owner_uid != uid && owner_uid != 0 {
            return Err(KilnError::permission(format!(
                "Legacy checkout {validated} is owned by UID {owner_uid}, not caller UID {uid}. \
                 That administrator should migrate it or run reynard dev link explicitly."
            )));
        }
        ensure_dir(etc_dir, 0o755, true)?;
        atomic_write_bytes(&etc_dir.join(uid.to_string()), format!("{validated}\n").as_bytes(), 0o644)?;
        validated
    } else {
        DEFAULT_TARGET.to_string()
    };
    fs::rename(legacy_conf, &backup).map_err(|e| {
        KilnError::general(format!(
            "Cannot move {} to {}: {e}",
            legacy_conf.display(),
            backup.display()
        ))
    })?;
    remove_if_exists(legacy_sudoers)?;
    Ok(MigrateResult {
        migrated_to,
        backup: backup.to_string_lossy().to_string(),
    })
}

fn unescape_double_quoted(s: &str) -> Option<String> {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars();
    while let Some(c) = chars.next() {
        if c == '\\' {
            let next = chars.next()?;
            if matches!(next, '"' | '\\' | '$' | '`') {
                out.push(next);
            } else {
                out.push('\\');
                out.push(next);
            }
        } else if matches!(c, '"' | '$' | '`') {
            return None;
        } else {
            out.push(c);
        }
    }
    Some(out)
}

/// Read legacy /etc/reynard.conf safely without sourcing it.
/// Returns `(value, error)`.
pub fn parse_legacy_reynard_conf(path: &Path) -> (Option<String>, Option<String>) {
    let meta = match fs::symlink_metadata(path) {
        Ok(m) => m,
        Err(_) => return (None, None),
    };
    if meta.file_type().is_symlink() || !meta.file_type().is_file() {
        return (None, Some(format!("{} is not a regular file", path.display())));
    }
    let raw = match fs::read_to_string(path) {
        Ok(s) => s,
        Err(e) => return (None, Some(format!("Cannot read {}: {e}", path.display()))),
    };
    let mut found: Vec<String> = Vec::new();
    for line in raw.lines() {
        let trimmed = line.trim();
        if trimmed.is_empty() || trimmed.starts_with('#') {
            continue;
        }
        let body = trimmed.strip_prefix("export ").map(str::trim_start).unwrap_or(trimmed);
        let Some(rhs) = body.strip_prefix("REYNARD_PATH=") else {
            return (
                None,
                Some(format!("{} contains unsupported syntax and was not sourced", path.display())),
            );
        };
        let val = if let Some(inner) = rhs.strip_prefix('"').and_then(|s| s.strip_suffix('"')) {
            match unescape_double_quoted(inner) {
                Some(v) => v,
                None => {
                    return (
                        None,
                        Some(format!("{} contains unsupported syntax and was not sourced", path.display())),
                    );
                }
            }
        } else if let Some(inner) = rhs.strip_prefix('\'').and_then(|s| s.strip_suffix('\'')) {
            if inner.contains('\'') {
                return (
                    None,
                    Some(format!("{} contains unsupported syntax and was not sourced", path.display())),
                );
            }
            inner.to_string()
        } else if !rhs.is_empty()
            && !rhs.chars().any(|c| c.is_whitespace() || matches!(c, '$' | '`' | ';' | '|' | '&' | '(' | ')' | '<' | '>' | '"' | '\''))
        {
            rhs.to_string()
        } else {
            return (
                None,
                Some(format!("{} contains unsupported syntax and was not sourced", path.display())),
            );
        };
        found.push(val);
    }
    if found.is_empty() {
        return (None, None);
    }
    if found.len() > 1 {
        return (None, Some(format!("{} defines REYNARD_PATH more than once", path.display())));
    }
    if has_control_chars(&found[0]) {
        return (None, Some(format!("{} contains control characters", path.display())));
    }
    (Some(found.remove(0)), None)
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn parses_legacy_conf_safely() {
        let tmp = TempDir::new().unwrap();
        let conf = tmp.path().join("reynard.conf");

        fs::write(&conf, "# comment\nREYNARD_PATH=\"/home/a/My Repo/reynard\"\n").unwrap();
        assert_eq!(
            parse_legacy_reynard_conf(&conf),
            (Some("/home/a/My Repo/reynard".to_string()), None)
        );

        fs::write(&conf, "export REYNARD_PATH='/home/a/reynard'\n").unwrap();
        assert_eq!(
            parse_legacy_reynard_conf(&conf),
            (Some("/home/a/reynard".to_string()), None)
        );

        fs::write(&conf, "REYNARD_PATH=$(id)\n").unwrap();
        let (v, e) = parse_legacy_reynard_conf(&conf);
        assert!(v.is_none() && e.is_some());

        fs::write(&conf, "REYNARD_PATH=/a\nREYNARD_PATH=/b\n").unwrap();
        let (v, e) = parse_legacy_reynard_conf(&conf);
        assert!(v.is_none() && e.unwrap().contains("more than once"));

        fs::write(&conf, "OTHER=1\n").unwrap();
        let (v, e) = parse_legacy_reynard_conf(&conf);
        assert!(v.is_none() && e.is_some());
    }

    #[test]
    fn rejects_invalid_checkout_paths() {
        assert!(validate_checkout("", ADMIN_GROUP).is_err());
        assert!(validate_checkout("relative/path", ADMIN_GROUP).is_err());
        assert!(validate_checkout("/tmp/bad\npath", ADMIN_GROUP).is_err());
        assert!(validate_checkout("/tmp/a/../../etc", ADMIN_GROUP).is_err());
    }
}

pub fn current_uid() -> u32 {
    getuid().as_raw()
}

pub fn read_active_desktop_link(uid: u32) -> Option<String> {
    for dir in [RUN_DEV_DIR, ETC_DEV_DIR] {
        let p = Path::new(dir).join(uid.to_string());
        if let Ok(meta) = fs::symlink_metadata(&p)
            && !meta.file_type().is_symlink()
            && meta.file_type().is_file()
            && let Ok(text) = fs::read_to_string(&p)
            && let Some(first) = text.lines().next()
        {
            let target = first.trim();
            if !target.is_empty() && target != DEFAULT_TARGET {
                return Some(target.to_string());
            }
        }
    }
    None
}
