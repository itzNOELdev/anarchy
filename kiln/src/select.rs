use crate::error::{KilnError, Result};
use crate::fs_util::{sha256_bytes, sha256_file};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::Path;
use std::process::Command;
use tempfile::TempDir;

pub const DEFAULT_MANIFEST_URL: &str = "https://reynard-linux.github.io/repo/pkgs/x86_64/manifest.json";

#[derive(Debug, Clone)]
pub struct PinEntry {
    pub app: String,
    pub commit: String,
}

pub fn read_pins(pins_path: &Path) -> Result<Vec<PinEntry>> {
    let raw = fs::read_to_string(pins_path).map_err(|e| {
        KilnError::invalid(format!("Missing pins file {}: {e}", pins_path.display()))
    })?;
    let mut pins = Vec::new();
    let mut seen = BTreeSet::new();
    for (idx, raw_line) in raw.lines().enumerate() {
        let line = raw_line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        let parts: Vec<&str> = line.split_whitespace().collect();
        if parts.len() != 2
            || parts[0].is_empty()
            || !parts[0].bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
            || parts[1].len() != 40
            || !parts[1].bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
        {
            return Err(KilnError::invalid(format!(
                "Malformed pins line {} in {}: {raw_line}",
                idx + 1,
                pins_path.display()
            )));
        }
        if !seen.insert(parts[0].to_string()) {
            return Err(KilnError::invalid(format!(
                "Duplicate pin for {} in {} (line {})",
                parts[0],
                pins_path.display(),
                idx + 1
            )));
        }
        pins.push(PinEntry {
            app: parts[0].to_string(),
            commit: parts[1].to_string(),
        });
    }
    if pins.is_empty() {
        return Err(KilnError::invalid(format!(
            "No pinned apps found in {}",
            pins_path.display()
        )));
    }
    Ok(pins)
}

fn valid_folder_name(name: &str) -> bool {
    !name.is_empty()
        && name != "."
        && name != ".."
        && name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'-'))
}

pub fn read_recipe_folders(app: &str, snapshot_dir: &Path) -> Result<Vec<String>> {
    let recipe = snapshot_dir.join(app).join("packaging/build.sh");
    let meta = fs::symlink_metadata(&recipe).map_err(|_| {
        KilnError::invalid(format!("Missing recipe for {app}: {}", recipe.display()))
    })?;
    if meta.file_type().is_symlink() || !meta.file_type().is_file() {
        return Err(KilnError::invalid(format!(
            "Invalid recipe file for {app}: {}",
            recipe.display()
        )));
    }
    let text = fs::read_to_string(&recipe)
        .map_err(|e| KilnError::general(format!("Cannot read {}: {e}", recipe.display())))?;
    let mut folders = vec![app.to_string()];
    for line in text.lines() {
        if let Some(extra) = line.strip_prefix("# reynard:folders=") {
            for item in extra.split(',') {
                let name = item.trim();
                if name.is_empty() {
                    continue;
                }
                if !valid_folder_name(name) {
                    return Err(KilnError::invalid(format!(
                        "Invalid folder name {name:?} in {}",
                        recipe.display()
                    )));
                }
                if !folders.iter().any(|f| f == name) {
                    folders.push(name.to_string());
                }
            }
            break;
        }
    }
    for folder in &folders {
        let p = snapshot_dir.join(folder);
        let m = fs::symlink_metadata(&p).map_err(|_| {
            KilnError::invalid(format!(
                "Required folder {folder} for {app} is missing in {}",
                snapshot_dir.display()
            ))
        })?;
        if m.file_type().is_symlink() || !m.file_type().is_dir() {
            return Err(KilnError::invalid(format!(
                "Required folder {folder} for {app} is symlinked or not a directory."
            )));
        }
    }
    Ok(folders)
}

/// Compute exact git tree SHA-1 for a folder without touching any repository's .git.
pub fn compute_folder_tree(folder_path: &Path) -> Result<String> {
    let tmp = TempDir::new()
        .map_err(|e| KilnError::general(format!("Cannot create temp dir: {e}")))?;
    let git_dir = tmp.path().join("git");
    let idx_file = tmp.path().join("index");
    let path_env = std::env::var("PATH").unwrap_or_else(|_| "/usr/bin:/bin".to_string());

    let init = Command::new("git")
        .env_clear()
        .env("PATH", &path_env)
        .env("LC_ALL", "C")
        .args(["init", "-q", "--bare"])
        .arg(&git_dir)
        .status()
        .map_err(|e| KilnError::general(format!("Cannot run git init: {e}")))?;
    if !init.success() {
        return Err(KilnError::general("git init --bare failed for tree hash."));
    }
    let add = Command::new("git")
        .env_clear()
        .env("PATH", &path_env)
        .env("LC_ALL", "C")
        .env("GIT_DIR", &git_dir)
        .env("GIT_INDEX_FILE", &idx_file)
        .env("GIT_WORK_TREE", folder_path)
        .args(["add", "-A", "--force"])
        .status()
        .map_err(|e| KilnError::general(format!("Cannot run git add: {e}")))?;
    if !add.success() {
        return Err(KilnError::general("git add failed for tree hash."));
    }
    let out = Command::new("git")
        .env_clear()
        .env("PATH", &path_env)
        .env("LC_ALL", "C")
        .env("GIT_DIR", &git_dir)
        .env("GIT_INDEX_FILE", &idx_file)
        .env("GIT_WORK_TREE", folder_path)
        .arg("write-tree")
        .output()
        .map_err(|e| KilnError::general(format!("Cannot run git write-tree: {e}")))?;
    if !out.status.success() {
        return Err(KilnError::general("git write-tree failed."));
    }
    Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
}

fn collect_files(root: &Path, dir: &Path, out: &mut Vec<String>) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let p = entry.path();
        let Ok(meta) = fs::symlink_metadata(&p) else {
            continue;
        };
        if meta.file_type().is_symlink() {
            continue;
        }
        if meta.file_type().is_dir() {
            collect_files(root, &p, out);
        } else if meta.file_type().is_file()
            && let Ok(rel) = p.strip_prefix(root)
        {
            out.push(rel.to_string_lossy().to_string());
        }
    }
}

/// Exact same recipe folder hash as packaging/runner/run-recipe.sh.
pub fn compute_recipe_hash(recipe_dir: &Path) -> Result<String> {
    let mut files = Vec::new();
    collect_files(recipe_dir, recipe_dir, &mut files);
    files.sort();
    let mut outer = Sha256::new();
    for rel in files {
        let inner = sha256_file(&recipe_dir.join(&rel))?;
        outer.update(format!("{inner}  ./{rel}\n").as_bytes());
    }
    Ok(hex::encode(outer.finalize()))
}

pub fn load_manifest(manifest_path: Option<&Path>) -> Result<serde_json::Value> {
    let env_path = std::env::var_os("PACKAGES_MANIFEST").map(std::path::PathBuf::from);
    let raw = if let Some(p) = manifest_path.map(std::path::PathBuf::from).or(env_path) {
        fs::read_to_string(&p).map_err(|e| {
            KilnError::network(format!("Cannot read manifest file {}: {e}", p.display()))
        })?
    } else {
        let out = Command::new("/usr/bin/curl")
            .args(["-fsSL", "--retry", "3", "--max-time", "30", DEFAULT_MANIFEST_URL])
            .output()
            .map_err(|e| KilnError::network(format!("Cannot run curl for manifest: {e}")))?;
        if !out.status.success() {
            return Err(KilnError::network(format!(
                "Cannot fetch published manifest {DEFAULT_MANIFEST_URL}: {}",
                String::from_utf8_lossy(&out.stderr).trim()
            )));
        }
        String::from_utf8(out.stdout)
            .map_err(|e| KilnError::corrupt(format!("Non-UTF-8 manifest: {e}")))?
    };
    let val: serde_json::Value = serde_json::from_str(&raw)
        .map_err(|e| KilnError::corrupt(format!("Corrupt package manifest JSON: {e}")))?;
    if !val.get("packages").is_some_and(|p| p.is_object()) {
        return Err(KilnError::corrupt(
            "Corrupt package manifest: missing 'packages' object.",
        ));
    }
    Ok(val)
}

fn parse_published_sources(entry: &serde_json::Value) -> BTreeMap<String, String> {
    let mut map = BTreeMap::new();
    let Some(arr) = entry.get("source").and_then(|s| s.as_array()) else {
        return map;
    };
    for item in arr {
        if let Some(s) = item.as_str()
            && let Some(payload) = s.strip_prefix("reynard:")
        {
            for pair in payload.split(',') {
                if let Some((folder, tree)) = pair.split_once('=') {
                    map.insert(folder.trim().to_string(), tree.trim().to_string());
                }
            }
        }
    }
    map
}

pub fn app_cache_key(
    recipe_hash: &str,
    folder_trees: &BTreeMap<String, String>,
    arch: &str,
    dep_inputs: &str,
    base_digest: &str,
) -> String {
    let canonical = serde_json::json!({
        "arch": arch,
        "baseDigest": base_digest,
        "depInputs": dep_inputs,
        "folderTrees": folder_trees,
        "recipeHash": recipe_hash
    });
    sha256_bytes(serde_json::to_string(&canonical).unwrap_or_default().as_bytes())
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AppDecision {
    pub app: String,
    pub pin_commit: String,
    pub action: String,
    pub reason: String,
    pub folders: BTreeMap<String, String>,
    pub recipe_hash: String,
    pub cache_key: String,
    pub published_rpms: Vec<String>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SelectionReport {
    pub version: u32,
    pub arch: String,
    pub base_digest: String,
    pub to_build: Vec<String>,
    pub to_reuse: Vec<String>,
    pub decisions: Vec<AppDecision>,
}

pub fn select_apps(
    snapshot_dir: &Path,
    manifest: &serde_json::Value,
    arch: &str,
    base_digest: &str,
    dep_inputs: &str,
) -> Result<SelectionReport> {
    let pins = read_pins(&snapshot_dir.join("packaging/pins"))?;
    let packages = manifest
        .get("packages")
        .and_then(|p| p.as_object())
        .ok_or_else(|| KilnError::corrupt("Manifest missing 'packages' object."))?;
    let mut tree_cache: BTreeMap<String, String> = BTreeMap::new();
    let mut to_build = Vec::new();
    let mut to_reuse = Vec::new();
    let mut decisions = Vec::new();

    for pin in pins {
        let folders = read_recipe_folders(&pin.app, snapshot_dir)?;
        let mut folder_trees = BTreeMap::new();
        for folder in &folders {
            let tree = if let Some(cached) = tree_cache.get(folder) {
                cached.clone()
            } else {
                let t = compute_folder_tree(&snapshot_dir.join(folder))?;
                tree_cache.insert(folder.clone(), t.clone());
                t
            };
            folder_trees.insert(folder.clone(), tree);
        }
        let recipe_hash = compute_recipe_hash(&snapshot_dir.join(&pin.app).join("packaging"))?;
        let ckey = app_cache_key(&recipe_hash, &folder_trees, arch, dep_inputs, base_digest);

        let (action, reason, published_rpms) = match packages.get(&pin.app) {
            None => ("build", "unpublished".to_string(), Vec::new()),
            Some(entry) => {
                let pub_sources = parse_published_sources(entry);
                let pub_rpms: Vec<String> = entry
                    .get("rpms")
                    .and_then(|r| r.as_array())
                    .map(|arr| {
                        arr.iter()
                            .filter_map(|item| item.as_array()?.first()?.as_str().map(String::from))
                            .collect()
                    })
                    .unwrap_or_default();
                let mut act = "reuse";
                let mut rsn = "matched_published".to_string();
                if let Some(pub_recipe) = entry.get("recipe").and_then(|r| r.as_str())
                    && !pub_recipe.is_empty()
                    && pub_recipe != recipe_hash
                {
                    act = "build";
                    rsn = "recipe_changed".to_string();
                } else if pub_sources.keys().cloned().collect::<BTreeSet<_>>()
                    != folders.iter().cloned().collect::<BTreeSet<_>>()
                {
                    act = "build";
                    rsn = "folder_set_changed".to_string();
                } else {
                    for folder in &folders {
                        if pub_sources.get(folder) != folder_trees.get(folder) {
                            act = "build";
                            rsn = if folder == &pin.app {
                                format!("folder_changed:{folder}")
                            } else {
                                format!("shared_folder_changed:{folder}")
                            };
                            break;
                        }
                    }
                }
                (act, rsn, pub_rpms)
            }
        };

        if action == "build" {
            to_build.push(pin.app.clone());
        } else {
            to_reuse.push(pin.app.clone());
        }

        decisions.push(AppDecision {
            app: pin.app,
            pin_commit: pin.commit,
            action: action.to_string(),
            reason,
            folders: folder_trees,
            recipe_hash,
            cache_key: ckey,
            published_rpms,
        });
    }

    Ok(SelectionReport {
        version: 1,
        arch: arch.to_string(),
        base_digest: base_digest.to_string(),
        to_build,
        to_reuse,
        decisions,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cache_key_changes_with_every_input() {
        let mut t1 = BTreeMap::new();
        t1.insert("a".to_string(), "1".to_string());
        let mut t2 = BTreeMap::new();
        t2.insert("a".to_string(), "2".to_string());
        let base = app_cache_key("r1", &t1, "x86_64", "d1", "b1");
        assert_eq!(base, app_cache_key("r1", &t1, "x86_64", "d1", "b1"));
        assert_ne!(base, app_cache_key("r2", &t1, "x86_64", "d1", "b1"));
        assert_ne!(base, app_cache_key("r1", &t2, "x86_64", "d1", "b1"));
        assert_ne!(base, app_cache_key("r1", &t1, "aarch64", "d1", "b1"));
        assert_ne!(base, app_cache_key("r1", &t1, "x86_64", "d2", "b1"));
        assert_ne!(base, app_cache_key("r1", &t1, "x86_64", "d1", "b2"));
    }

    #[test]
    fn selects_dirty_and_shared_folder_dependents() {
        let dir = TempDir::new().unwrap();
        let snap = dir.path();
        fs::create_dir_all(snap.join("packaging")).unwrap();
        fs::create_dir_all(snap.join("albino/packaging")).unwrap();
        fs::create_dir_all(snap.join("burrow/packaging")).unwrap();
        fs::create_dir_all(snap.join("dook")).unwrap();
        fs::write(snap.join("albino/packaging/build.sh"), "#!/bin/bash\n").unwrap();
        fs::write(snap.join("albino/main.rs"), "v1").unwrap();
        fs::write(snap.join("burrow/packaging/build.sh"), "#!/bin/bash\n# reynard:folders=dook\n").unwrap();
        fs::write(snap.join("dook/lib.rs"), "v1").unwrap();
        let c = "1".repeat(40);
        fs::write(snap.join("packaging/pins"), format!("albino {c}\nburrow {c}\n")).unwrap();

        let ta = compute_folder_tree(&snap.join("albino")).unwrap();
        let tb = compute_folder_tree(&snap.join("burrow")).unwrap();
        let td = compute_folder_tree(&snap.join("dook")).unwrap();
        let manifest = serde_json::json!({
            "packages": {
                "albino": { "source": [format!("reynard:albino={ta}")], "rpms": [["albino", "1"]] },
                "burrow": { "source": [format!("reynard:burrow={tb},dook={td}")], "rpms": [["burrow", "1"]] }
            }
        });
        assert!(select_apps(snap, &manifest, "x86_64", "b", "d").unwrap().to_build.is_empty());

        fs::write(snap.join("dook/lib.rs"), "v2").unwrap();
        let r = select_apps(snap, &manifest, "x86_64", "b", "d").unwrap();
        assert_eq!(r.to_build, vec!["burrow"]);
        assert_eq!(r.to_reuse, vec!["albino"]);
    }
}
