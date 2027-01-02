use crate::error::{KilnError, Result};
use crate::fs_util::{atomic_write_bytes, atomic_write_json, file_digest_or_absent, has_control_chars, read_regular_string};
use crate::identity::PackageList;
use rustix::process::geteuid;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

pub const PACKAGES_FILE: &str = "/etc/reynard/image/packages.json";
pub const BASE_INVENTORY_FILE: &str = "/usr/share/reynard/image/base-packages.json";
pub const POLICY_FILE: &str = "/usr/share/reynard/default/reynard/image-removable-packages.json";
pub const PROTECTED_DNF_FILE: &str = "/etc/dnf/protected.d/reynard-base.conf";

const KERNEL_EXACT: &[&str] = &[
    "kernel",
    "kernel-core",
    "kernel-modules",
    "kernel-modules-core",
    "kernel-modules-extra",
];

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RemovalPolicy {
    pub version: u32,
    pub removable: Vec<String>,
    pub terminal_group: Vec<String>,
}

impl Default for RemovalPolicy {
    fn default() -> Self {
        Self {
            version: 1,
            removable: [
                "albino",
                "fcitx5-chewing",
                "fcitx5-chinese-addons",
                "fcitx5-hangul",
                "fcitx5-mozc",
                "fcitx5-table-extra",
                "ghostty",
                "helium-drm",
                "imv",
                "kde-partitionmanager",
                "kitty",
                "mpv",
                "papers",
                "stash",
            ]
            .into_iter()
            .map(String::from)
            .collect(),
            terminal_group: ["ghostty", "kitty", "foot"]
                .into_iter()
                .map(String::from)
                .collect(),
        }
    }
}

pub fn effective_packages_path() -> PathBuf {
    if !geteuid().is_root()
        && let Some(p) = std::env::var_os("REYNARD_PACKAGES_FILE")
    {
        return PathBuf::from(p);
    }
    PathBuf::from(PACKAGES_FILE)
}

pub fn validate_package_name(name: &str) -> Result<()> {
    if name.is_empty() || has_control_chars(name) {
        return Err(KilnError::invalid(format!("Invalid package name: {name:?}")));
    }
    if name.starts_with('-') {
        return Err(KilnError::invalid(format!(
            "Options are not accepted as package names: {name}"
        )));
    }
    if name.starts_with('@') {
        return Err(KilnError::invalid(format!(
            "Package groups are not supported: {name}. Name individual packages instead."
        )));
    }
    if name.contains("://") || name.contains('/') || name.contains('\\') {
        return Err(KilnError::invalid(format!(
            "Paths and URLs are not accepted as package names: {name}"
        )));
    }
    if name.chars().any(|c| matches!(c, '*' | '?' | '[' | ']' | '{' | '}' | ' ' | '\t')) {
        return Err(KilnError::invalid(format!(
            "Globs and whitespace are not accepted: {name}. Supply exact package names."
        )));
    }
    if name.ends_with(".rpm") {
        return Err(KilnError::invalid(format!(
            "RPM filenames are not accepted: {name}. Supply the package name only."
        )));
    }
    let bytes = name.as_bytes();
    if bytes.len() > 128
        || !bytes[0].is_ascii_alphanumeric()
        || !bytes
            .iter()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'+' | b'-'))
    {
        return Err(KilnError::invalid(format!("Malformed package name: {name}")));
    }
    Ok(())
}

pub fn is_kernel_package(name: &str) -> bool {
    KERNEL_EXACT.contains(&name)
        || name.starts_with("kernel-")
        || name.starts_with("kmod-")
        || name.starts_with("akmod-")
}

pub fn load_policy(policy_path: Option<&Path>) -> Result<RemovalPolicy> {
    let path = match policy_path {
        Some(p) => p.to_path_buf(),
        None => {
            let p = PathBuf::from(POLICY_FILE);
            if p.is_file() {
                p
            } else {
                return Ok(RemovalPolicy::default());
            }
        }
    };
    if !path.exists() {
        return Ok(RemovalPolicy::default());
    }
    let raw = read_regular_string(&path)?;
    let mut p: RemovalPolicy = serde_json::from_str(&raw)
        .map_err(|e| KilnError::corrupt(format!("Cannot parse removal policy {}: {e}", path.display())))?;
    if p.version != 1 {
        return Err(KilnError::corrupt(format!(
            "Unsupported removal policy schema in {}",
            path.display()
        )));
    }
    p.removable.sort();
    p.removable.dedup();
    Ok(p)
}

pub fn validate_packages_list(list: &PackageList, path_label: &str) -> Result<PackageList> {
    if list.version != 1 {
        return Err(KilnError::corrupt(format!(
            "{path_label} has unsupported version {} (expected 1; left untouched).",
            list.version
        )));
    }
    for (field, items) in [("add", &list.add), ("remove", &list.remove)] {
        for name in items {
            validate_package_name(name).map_err(|e| {
                KilnError::corrupt(format!("{path_label}: invalid {field} entry: {e}"))
            })?;
        }
        let unique: BTreeSet<&str> = items.iter().map(String::as_str).collect();
        if unique.len() != items.len() {
            return Err(KilnError::corrupt(format!(
                "{path_label}: '{field}' contains duplicate entries (left untouched)."
            )));
        }
        let mut sorted = items.clone();
        sorted.sort();
        if &sorted != items {
            return Err(KilnError::corrupt(format!(
                "{path_label}: '{field}' is not sorted (left untouched)."
            )));
        }
    }
    let add_set: BTreeSet<&str> = list.add.iter().map(String::as_str).collect();
    let rem_set: BTreeSet<&str> = list.remove.iter().map(String::as_str).collect();
    if let Some(both) = add_set.intersection(&rem_set).next() {
        return Err(KilnError::corrupt(format!(
            "{path_label}: '{both}' appears in both add and remove (left untouched)."
        )));
    }
    Ok(list.clone())
}

pub fn read_packages_list(path: &Path) -> Result<PackageList> {
    if !path.exists() && path.symlink_metadata().is_err() {
        return Ok(PackageList::default());
    }
    let raw = read_regular_string(path).map_err(|e| {
        KilnError::corrupt(format!("{e} File was left untouched."))
    })?;
    let parsed: PackageList = serde_json::from_str(&raw).map_err(|e| {
        KilnError::corrupt(format!(
            "{} is corrupt and was left untouched: {e}. Back it up or replace it with '{{\"version\":1,\"add\":[],\"remove\":[]}}'.",
            path.display()
        ))
    })?;
    validate_packages_list(&parsed, &path.to_string_lossy())
}

pub fn render_dnf_steps(packages: &PackageList) -> Vec<String> {
    let mut steps = Vec::new();
    let mut remove = packages.remove.clone();
    remove.sort();
    remove.dedup();
    let mut add = packages.add.clone();
    add.sort();
    add.dedup();

    if !remove.is_empty() {
        let mut lines = vec!["RUN dnf5 remove -y --setopt=clean_requirements_on_remove=False \\".to_string()];
        for (i, pkg) in remove.iter().enumerate() {
            let suffix = if i + 1 < remove.len() { " \\" } else { "" };
            lines.push(format!("  {pkg}{suffix}"));
        }
        steps.push(lines.join("\n"));
    }
    if !add.is_empty() {
        let mut lines = vec!["RUN dnf5 install -y --setopt=install_weak_deps=False \\".to_string()];
        for (i, pkg) in add.iter().enumerate() {
            let suffix = if i + 1 < add.len() { " \\" } else { "" };
            lines.push(format!("  {pkg}{suffix}"));
        }
        steps.push(lines.join("\n"));
    }
    steps
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BaseInventory {
    pub version: u32,
    pub kernel: String,
    pub packages: BTreeMap<String, String>,
    pub protected: Vec<String>,
}

pub fn read_base_inventory(path: &Path) -> Result<Option<BaseInventory>> {
    if !path.is_file() {
        return Ok(None);
    }
    let raw = read_regular_string(path)?;
    let inv: BaseInventory = serde_json::from_str(&raw)
        .map_err(|e| KilnError::corrupt(format!("Invalid base inventory {}: {e}", path.display())))?;
    Ok(Some(inv))
}

pub fn capture_base_inventory(inv_path: &Path, protected_path: &Path) -> Result<BaseInventory> {
    let policy = load_policy(None)?;
    let removable: BTreeSet<&str> = policy.removable.iter().map(String::as_str).collect();
    let kernel_out = Command::new("ls")
        .arg("/usr/lib/modules")
        .output()
        .map_err(|e| KilnError::general(format!("Cannot list /usr/lib/modules: {e}")))?;
    let kernel = String::from_utf8_lossy(&kernel_out.stdout)
        .lines()
        .next()
        .unwrap_or("")
        .trim()
        .to_string();

    let rpm_out = Command::new("rpm")
        .args(["-qa", "--qf", "%{NAME}\t%{EVR}.%{ARCH}\n"])
        .output()
        .map_err(|e| KilnError::general(format!("Cannot query installed RPMs: {e}")))?;
    if !rpm_out.status.success() {
        return Err(KilnError::general("rpm -qa failed while capturing base inventory."));
    }
    let mut packages = BTreeMap::new();
    for line in String::from_utf8_lossy(&rpm_out.stdout).lines() {
        if let Some((name, evr)) = line.split_once('\t') {
            packages.insert(name.trim().to_string(), evr.trim().to_string());
        }
    }
    let protected: Vec<String> = packages
        .keys()
        .filter(|n| !removable.contains(n.as_str()))
        .cloned()
        .collect();

    let inv = BaseInventory {
        version: 1,
        kernel,
        packages,
        protected: protected.clone(),
    };
    atomic_write_json(inv_path, &inv, 0o644)?;
    let mut prot_text = protected.join("\n");
    prot_text.push('\n');
    atomic_write_bytes(protected_path, prot_text.as_bytes(), 0o644)?;
    Ok(inv)
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct TransitionResult {
    pub before: PackageList,
    pub after: PackageList,
    pub changed: bool,
    pub added: Vec<String>,
    pub cleared_add: Vec<String>,
    pub removed: Vec<String>,
    pub cleared_remove: Vec<String>,
    pub noops: Vec<String>,
    pub refused: Vec<String>,
    pub missing: Vec<String>,
}

/// Apply the Phase 4.4 base-relative transition table purely (no DNF calls).
pub fn compute_transitions<F>(
    current: &PackageList,
    base_names: &BTreeSet<String>,
    policy: &RemovalPolicy,
    add_req: &[String],
    remove_req: &[String],
    check_available: F,
) -> Result<TransitionResult>
where
    F: Fn(&str) -> &'static str,
{
    let add_set: BTreeSet<String> = add_req.iter().cloned().collect();
    let rem_set: BTreeSet<String> = remove_req.iter().cloned().collect();
    for n in add_set.iter().chain(rem_set.iter()) {
        validate_package_name(n)?;
    }
    if let Some(both) = add_set.intersection(&rem_set).next() {
        return Err(KilnError::invalid(format!(
            "Package '{both}' cannot be both added and removed in the same operation."
        )));
    }

    let removable: BTreeSet<&str> = policy.removable.iter().map(String::as_str).collect();
    let mut next_add: BTreeSet<String> = current.add.iter().cloned().collect();
    let mut next_rem: BTreeSet<String> = current.remove.iter().cloned().collect();

    let mut added = Vec::new();
    let mut cleared_add = Vec::new();
    let mut removed = Vec::new();
    let mut cleared_remove = Vec::new();
    let mut noops = Vec::new();
    let mut refused = Vec::new();
    let mut missing = Vec::new();

    for name in add_set {
        if is_kernel_package(&name) {
            refused.push(format!("{name}: kernel packages cannot be changed via the package list"));
            continue;
        }
        if base_names.contains(&name) {
            if next_rem.remove(&name) {
                cleared_remove.push(name);
            } else {
                noops.push(format!("{name}: already included in base image"));
            }
        } else if next_add.contains(&name) {
            noops.push(format!("{name}: already added"));
        } else {
            match check_available(&name) {
                "available" => {
                    next_add.insert(name.clone());
                    added.push(name);
                }
                "network" => {
                    return Err(KilnError::network(format!(
                        "Could not check '{name}' because Fedora repositories could not be reached."
                    )));
                }
                _ => {
                    missing.push(name);
                }
            }
        }
    }

    for name in rem_set {
        if is_kernel_package(&name) {
            refused.push(format!("{name}: kernel packages cannot be removed"));
            continue;
        }
        if base_names.contains(&name) {
            if next_rem.contains(&name) {
                noops.push(format!("{name}: already marked removed"));
            } else if removable.contains(name.as_str()) {
                next_rem.insert(name.clone());
                removed.push(name);
            } else {
                refused.push(format!("{name}: protected base package"));
            }
        } else if next_add.remove(&name) {
            // Works even if vanished upstream (Phase 4.4).
            cleared_add.push(name);
        } else {
            noops.push(format!("{name}: not installed in base image or user additions"));
        }
    }

    // Enforce terminal group guard: at least one of ghostty/kitty/foot must remain.
    let term_group: BTreeSet<&str> = policy.terminal_group.iter().map(String::as_str).collect();
    let remaining_terms = term_group
        .iter()
        .filter(|&&t| (base_names.contains(t) && !next_rem.contains(t)) || next_add.contains(t))
        .count();
    if remaining_terms == 0 {
        return Err(KilnError::invalid(format!(
            "At least one terminal ({}) must remain installed.",
            policy.terminal_group.join(", ")
        )));
    }

    let after = PackageList {
        version: 1,
        add: next_add.into_iter().collect(),
        remove: next_rem.into_iter().collect(),
    };
    let changed = &after != current;
    Ok(TransitionResult {
        before: current.clone(),
        after,
        changed,
        added,
        cleared_add,
        removed,
        cleared_remove,
        noops,
        refused,
        missing,
    })
}

pub fn classify_dnf_error(stderr: &str) -> &'static str {
    let low = stderr.to_lowercase();
    const NETWORK: &[&str] = &[
        "cannot download",
        "curl error",
        "could not resolve host",
        "failed to download metadata",
        "status code: 5",
        "timeout",
        "connection refused",
        "network is unreachable",
        "no url",
        "repomd.xml",
    ];
    if NETWORK.iter().any(|m| low.contains(m)) {
        "network"
    } else {
        "missing"
    }
}

pub fn dnf_check_available(name: &str, arch: &str, cacheonly: bool) -> &'static str {
    let mut cmd = Command::new("/usr/bin/dnf5");
    cmd.args(["-q", "repoquery", "--available", "--arch", &format!("{arch},noarch")]);
    if cacheonly {
        cmd.arg("-C");
    }
    cmd.args(["--qf", "%{name}\n", name]);
    let Ok(out) = cmd.output() else {
        return "network";
    };
    if !out.status.success() {
        return classify_dnf_error(&String::from_utf8_lossy(&out.stderr));
    }
    let text = String::from_utf8_lossy(&out.stdout);
    if text.lines().any(|l| l.trim() == name) {
        "available"
    } else {
        "missing"
    }
}

pub fn dnf_search(words: &[String]) -> Result<i32> {
    if words.is_empty() {
        return Err(KilnError::invalid("Usage: kiln search <words...>"));
    }
    let out = Command::new("/usr/bin/dnf5")
        .arg("search")
        .args(words)
        .output()
        .map_err(|e| KilnError::general(format!("Cannot run dnf5: {e}")))?;
    let stdout = String::from_utf8_lossy(&out.stdout);
    let stderr = String::from_utf8_lossy(&out.stderr);
    if !out.status.success() {
        if classify_dnf_error(&stderr) == "network" {
            return Err(KilnError::network(format!(
                "Could not reach Fedora repositories:\n{}",
                stderr.trim()
            )));
        }
        println!("No matching Fedora packages found.");
        println!("For other software, try 'reynard software', Flathub, or a custom Containerfile.");
        return Ok(0);
    }
    print!("{stdout}");
    Ok(0)
}

#[derive(Debug, Default)]
pub struct ParsedTx {
    pub installing: Vec<String>,
    pub installing_deps: Vec<String>,
    pub upgrading: Vec<String>,
    pub downgrading: Vec<String>,
    pub removing: Vec<String>,
    pub removing_deps: Vec<String>,
    pub removing_unused: Vec<String>,
}

pub fn parse_dnf_transaction(text: &str) -> ParsedTx {
    let mut tx = ParsedTx::default();
    let mut section = "";
    for raw in text.lines() {
        let trimmed = raw.trim();
        match trimmed {
            "Installing:" => { section = "installing"; continue; }
            "Installing dependencies:" => { section = "installing_deps"; continue; }
            "Upgrading:" => { section = "upgrading"; continue; }
            "Downgrading:" => { section = "downgrading"; continue; }
            "Removing:" => { section = "removing"; continue; }
            "Removing dependent packages:" => { section = "removing_deps"; continue; }
            "Removing unused dependencies:" => { section = "removing_unused"; continue; }
            "Transaction Summary:" | "Is this ok [y/N]:" | "Operation aborted by the user." => {
                section = "";
                continue;
            }
            _ => {}
        }
        if section.is_empty() || trimmed.is_empty() || !raw.starts_with(' ') {
            continue;
        }
        if let Some(pkg) = trimmed.split_whitespace().next()
            && !pkg.starts_with("replacing")
        {
            match section {
                "installing" => tx.installing.push(pkg.to_string()),
                "installing_deps" => tx.installing_deps.push(pkg.to_string()),
                "upgrading" => tx.upgrading.push(pkg.to_string()),
                "downgrading" => tx.downgrading.push(pkg.to_string()),
                "removing" => tx.removing.push(pkg.to_string()),
                "removing_deps" => tx.removing_deps.push(pkg.to_string()),
                "removing_unused" => tx.removing_unused.push(pkg.to_string()),
                _ => {}
            }
        }
    }
    tx
}

/// Returns `Ok(Some((reason, would_remove)))` when a removal would also drop
/// protected, unexpected, or kernel packages; `Ok(None)` when safe.
pub fn check_dnf_removal_details(
    remove: &[String],
    base_names: &BTreeSet<String>,
    policy: &RemovalPolicy,
) -> Result<Option<(String, Vec<String>)>> {
    if remove.is_empty() {
        return Ok(None);
    }
    let out = Command::new("/usr/bin/dnf5")
        .args([
            "remove",
            "--setopt=clean_requirements_on_remove=False",
            "--setopt=protected_packages=",
            "--assumeno",
        ])
        .args(remove)
        .output()
        .map_err(|e| KilnError::general(format!("Cannot run dnf5 remove check: {e}")))?;
    let combined = format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stdout),
        String::from_utf8_lossy(&out.stderr)
    );
    let parsed = parse_dnf_transaction(&combined);
    let requested: BTreeSet<&str> = remove.iter().map(String::as_str).collect();
    let removable: BTreeSet<&str> = policy.removable.iter().map(String::as_str).collect();
    let mut all_removed: BTreeSet<String> = BTreeSet::new();
    for name in parsed
        .removing
        .into_iter()
        .chain(parsed.removing_deps)
        .chain(parsed.removing_unused)
    {
        all_removed.insert(name);
    }
    let unexpected: Vec<String> = all_removed
        .iter()
        .filter(|p| !requested.contains(p.as_str()) && base_names.contains(p.as_str()))
        .cloned()
        .collect();
    let disallowed: Vec<String> = all_removed
        .iter()
        .filter(|p| base_names.contains(p.as_str()) && !removable.contains(p.as_str()))
        .cloned()
        .collect();
    let kernels: Vec<String> = all_removed
        .iter()
        .filter(|p| is_kernel_package(p))
        .cloned()
        .collect();
    if !unexpected.is_empty() || !disallowed.is_empty() || !kernels.is_empty() {
        let mut all_list: Vec<String> = all_removed.into_iter().collect();
        all_list.sort();
        let msg = format!(
            "Refusing removal of {}: would also remove protected/dependent package(s): {}",
            remove.join(", "),
            all_list.join(", ")
        );
        return Ok(Some((msg, all_list)));
    }
    if !out.status.success() && !combined.to_lowercase().contains("operation aborted") {
        return Err(KilnError::general(format!(
            "DNF transaction check failed: {}",
            combined.trim()
        )));
    }
    Ok(None)
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CommitPayload {
    pub expected_digest: String,
    #[serde(alias = "after")]
    pub packages: PackageList,
}

pub fn commit_packages_json(stdin_bytes: &[u8], pkg_path: &Path) -> Result<PackageList> {
    let payload: CommitPayload = serde_json::from_slice(stdin_bytes)
        .map_err(|e| KilnError::invalid(format!("Invalid commit payload: {e}")))?;
    let clean = validate_packages_list(&payload.packages, "proposed packages.json")?;
    let current_digest = file_digest_or_absent(pkg_path)?;
    if current_digest != payload.expected_digest {
        return Err(KilnError::conflict(format!(
            "{} changed concurrently (expected {}, found {}). Re-run your edit.",
            pkg_path.display(),
            &payload.expected_digest[..payload.expected_digest.len().min(12)],
            &current_digest[..current_digest.len().min(12)],
        )));
    }
    if let Some(p) = pkg_path.parent() {
        fs::create_dir_all(p)
            .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", p.display())))?;
    }
    atomic_write_json(pkg_path, &clean, 0o644)?;
    Ok(clean)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn validates_package_names() {
        for ok in ["htop", "fcitx5-mozc", "gcc-c++", "libX11.so", "foo_bar"] {
            assert!(validate_package_name(ok).is_ok(), "{ok}");
        }
        for bad in ["", "-y", "@kde", "http://x/y.rpm", "a/b", "htop*", "foo.rpm", "a b"] {
            assert!(validate_package_name(bad).is_err(), "{bad}");
        }
    }

    #[test]
    fn commit_digest_conflict_preserves_bytes() {
        let tmp = tempfile::TempDir::new().unwrap();
        let pkg = tmp.path().join("packages.json");
        let original = "{\"version\": 1, \"add\": [\"htop\"], \"remove\": []}\n";
        fs::write(&pkg, original).unwrap();
        let stale = serde_json::json!({
            "expectedDigest": "stale",
            "after": {"version": 1, "add": ["ripgrep"], "remove": []}
        });
        let err = commit_packages_json(&serde_json::to_vec(&stale).unwrap(), &pkg).unwrap_err();
        assert_eq!(err.exit_code(), 4);
        assert_eq!(fs::read_to_string(&pkg).unwrap(), original);

        let cur_digest = file_digest_or_absent(&pkg).unwrap();
        let valid = serde_json::json!({
            "expectedDigest": cur_digest,
            "packages": {"version": 1, "add": ["ripgrep"], "remove": []}
        });
        let saved = commit_packages_json(&serde_json::to_vec(&valid).unwrap(), &pkg).unwrap();
        assert_eq!(saved.add, vec!["ripgrep"]);
    }

    #[test]
    fn rejects_corrupt_package_lists_untouched() {
        let tmp = tempfile::TempDir::new().unwrap();
        for raw in [
            "{not json",
            "[]",
            "{\"version\":2,\"add\":[],\"remove\":[]}",
            "{\"version\":1,\"add\":[\"b\",\"a\"],\"remove\":[]}",
            "{\"version\":1,\"add\":[\"a\",\"a\"],\"remove\":[]}",
            "{\"version\":1,\"add\":[\"a\"],\"remove\":[\"a\"]}",
            "{\"version\":1,\"add\":[\"a\"],\"remove\":[],\"extra\":1}",
        ] {
            let p = tmp.path().join("bad.json");
            fs::write(&p, raw).unwrap();
            assert!(read_packages_list(&p).is_err(), "should reject {raw}");
            assert_eq!(fs::read_to_string(&p).unwrap(), raw);
        }
    }

    #[test]
    fn transition_table_and_guards() {
        let base: BTreeSet<String> = ["hyprland", "foot", "papers", "ghostty"]
            .into_iter()
            .map(String::from)
            .collect();
        let policy = RemovalPolicy::default();
        let cur = PackageList::default();

        let t1 = compute_transitions(&cur, &base, &policy, &["htop".into()], &["papers".into()], |_| "available").unwrap();
        assert_eq!(t1.after.add, vec!["htop"]);
        assert_eq!(t1.after.remove, vec!["papers"]);

        // Vanished user addition can still be removed.
        let t2 = compute_transitions(&t1.after, &base, &policy, &[], &["htop".into()], |_| "missing").unwrap();
        assert!(t2.after.add.is_empty());
        assert_eq!(t2.cleared_add, vec!["htop"]);

        // Protected base & kernel refused.
        let t3 = compute_transitions(&cur, &base, &policy, &["kernel".into()], &["hyprland".into()], |_| "available").unwrap();
        assert_eq!(t3.refused.len(), 2);

        // Mixed add+remove conflict refused.
        assert!(compute_transitions(&cur, &base, &policy, &["htop".into()], &["htop".into()], |_| "available").is_err());

        // Terminal guard blocks emptying ghostty+kitty+foot.
        let only_ghostty: BTreeSet<String> = ["ghostty"].into_iter().map(String::from).collect();
        assert!(compute_transitions(&cur, &only_ghostty, &policy, &[], &["ghostty".into()], |_| "available").is_err());
    }

    #[test]
    fn deterministic_dnf_render() {
        let p = PackageList {
            version: 1,
            add: vec!["ripgrep".into(), "htop".into()],
            remove: vec!["papers".into()],
        };
        let steps = render_dnf_steps(&p);
        assert_eq!(steps.len(), 2);
        assert!(steps[0].starts_with("RUN dnf5 remove -y --setopt=clean_requirements_on_remove=False"));
        assert!(steps[1].starts_with("RUN dnf5 install -y --setopt=install_weak_deps=False"));
        assert!(steps[1].find("htop").unwrap() < steps[1].find("ripgrep").unwrap());
    }
}
