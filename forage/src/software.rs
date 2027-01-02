use std::collections::{BTreeSet, HashMap, HashSet};
use std::env;
use std::fs::{self, OpenOptions};
use std::io::{self, IsTerminal};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::Mutex;
use std::thread;

use rustix::fs::{FlockOperation, flock};

use crate::catalog::{
    CatalogEntry, find_all_in_path, find_in_path, installers_dir, is_flatpak_app_id, load_catalog,
    load_image_manifest, mise_tool_key, mise_tool_pinned, rpm_installed_batch,
    rpm_installed_single,
};

fn usage() {
    eprintln!(
        "Usage: reynard-software <list|status <id>|installed <id>...|install <id>...|remove <id>...|data <id>|delete-data <id>>"
    );
}

fn tr(key: &str, args: &[&str]) -> String {
    Command::new("reynard-i18n")
        .arg(key)
        .args(args)
        .stdin(Stdio::null())
        .output()
        .map(|o| {
            let s = String::from_utf8_lossy(&o.stdout).trim().to_string();
            if s.is_empty() { key.to_string() } else { s }
        })
        .unwrap_or_else(|_| key.to_string())
}

fn lookup_entry(catalog: &[CatalogEntry], id: &str, op: &str) -> Result<CatalogEntry, i32> {
    if let Some(entry) = catalog.iter().find(|e| e.id == id) {
        return Ok(entry.clone());
    }
    if matches!(op, "remove" | "data" | "delete-data") && is_flatpak_app_id(id) {
        return Ok(CatalogEntry::flatpak_fallback(id, None));
    }
    eprintln!("reynard-software: unknown software id '{id}'");
    Err(1)
}

fn with_lock<F>(f: F) -> i32
where
    F: FnOnce() -> i32,
{
    let lock_dir = env::var("XDG_RUNTIME_DIR")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "/tmp".to_string());
    let lock_path = PathBuf::from(lock_dir).join("reynard-software.lock");
    let file = match OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(false)
        .open(&lock_path)
    {
        Ok(f) => f,
        Err(e) => {
            eprintln!(
                "reynard-software: failed to open lock {}: {e}",
                lock_path.display()
            );
            return 1;
        }
    };
    if flock(&file, FlockOperation::NonBlockingLockExclusive).is_err() {
        println!("{}", tr("install.waiting", &[]));
        if let Err(err) = flock(&file, FlockOperation::LockExclusive) {
            eprintln!("reynard-software: lock failed: {err}");
            return 1;
        }
    }
    let status = f();
    drop(file);
    status
}

fn flatpak_new_scope() -> &'static str {
    let groups = Command::new("id")
        .arg("-nG")
        .stdin(Stdio::null())
        .output()
        .map(|o| String::from_utf8_lossy(&o.stdout).into_owned())
        .unwrap_or_default();
    if groups.split_ascii_whitespace().any(|g| g == "wheel") {
        "system"
    } else {
        "user"
    }
}

fn flatpak_scope(app_id: &str) -> Option<&'static str> {
    for scope in ["user", "system"] {
        let ok = Command::new("flatpak")
            .args(["info", &format!("--{scope}"), app_id])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .is_ok_and(|s| s.success());
        if ok {
            return Some(scope);
        }
    }
    None
}

fn flatpak_remote(scope: &str, name: &str, url: &str) -> i32 {
    let Some(path) = find_in_path("flatpak") else {
        return 0;
    };
    if path != Path::new("/usr/bin/flatpak") {
        return 0;
    }
    Command::new("flatpak")
        .args([
            "remote-add",
            &format!("--{scope}"),
            "--if-not-exists",
            name,
            url,
        ])
        .stdin(Stdio::null())
        .status()
        .map(|s| s.code().unwrap_or(1))
        .unwrap_or(1)
}

fn flatpak_remove_unused(scope: &str) {
    let busy = Command::new("pgrep")
        .args(["-f", "^([^ ]*/)?flatpak ([^ ]+ )*(install|update)( |$)"])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success());
    if busy {
        return;
    }
    let ok = Command::new("flatpak")
        .args(["uninstall", &format!("--{scope}"), "--unused", "-y"])
        .stdin(Stdio::null())
        .status()
        .is_ok_and(|s| s.success());
    if !ok {
        eprintln!(
            "The runtimes nothing uses any more could not be removed. Try 'flatpak uninstall --unused' later."
        );
    }
}

fn mise_installed_single(entry: &CatalogEntry) -> bool {
    for ref_str in entry.refs() {
        let key = mise_tool_key(&ref_str);
        let ok = Command::new("mise")
            .args(["ls", "--installed", &key])
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output()
            .is_ok_and(|o| !String::from_utf8_lossy(&o.stdout).trim().is_empty());
        if !ok {
            return false;
        }
    }
    true
}

fn mise_install(entry: &CatalogEntry) -> i32 {
    let mut all_refs = entry.requires.clone();
    all_refs.extend(entry.refs());
    for ref_str in all_refs {
        let tool = mise_tool_key(&ref_str);
        let status = if mise_tool_pinned(&tool) {
            Command::new("mise")
                .args(["install", &tool])
                .stdin(Stdio::inherit())
                .status()
        } else {
            Command::new("mise")
                .args(["use", "--global", &ref_str])
                .stdin(Stdio::inherit())
                .status()
        };
        let ok = status.is_ok_and(|s| s.success());
        if !ok {
            eprintln!(
                "Could not install {} from {ref_str} with mise. Check your network, then try 'reynard software install {}' again.",
                entry.display_name(),
                entry.id
            );
            return 1;
        }
    }
    0
}

fn mise_remove(entry: &CatalogEntry) -> i32 {
    let mut status = 0;
    for ref_str in entry.refs() {
        let tool = mise_tool_key(&ref_str);
        let _ = Command::new("mise")
            .args(["rm", "-g", &tool])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status();
        let ok = Command::new("mise")
            .args(["uninstall", &tool, "--all"])
            .stdin(Stdio::null())
            .status()
            .is_ok_and(|s| s.success());
        if !ok {
            status = 1;
        }
    }
    status
}

fn entry_setup(entry: &CatalogEntry) -> i32 {
    if entry.setup.is_empty() {
        return 0;
    }
    let ok = Command::new(&entry.setup[0])
        .args(&entry.setup[1..])
        .stdin(Stdio::inherit())
        .status()
        .is_ok_and(|s| s.success());
    if !ok {
        eprintln!(
            "reynard-software: {} is installed, but setting it up failed",
            entry.display_name()
        );
        return 1;
    }
    0
}

fn agent_location(id: &str) -> Option<PathBuf> {
    let loc = find_all_in_path(id)
        .into_iter()
        .find(|p| !p.to_string_lossy().contains("/reynard/agent-accounts/bin/"))?;
    let s = loc.to_string_lossy();
    if s == format!("/usr/bin/{id}") || s == format!("/bin/{id}") {
        let ok = Command::new("reynard-agent-cpu-supported")
            .arg(id)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status()
            .is_ok_and(|st| st.success());
        if !ok {
            return None;
        }
    }
    Some(loc)
}

fn agent_status(entry: &CatalogEntry) -> String {
    let Some(loc) = agent_location(&entry.id) else {
        return "not installed".to_string();
    };
    if loc.to_string_lossy().contains("/mise/") {
        "installed (mise)".to_string()
    } else if entry.manager == "installer" {
        "installed (installer)".to_string()
    } else {
        format!("installed ({})", loc.display())
    }
}

fn agent_installed(entry: &CatalogEntry) {
    let ok = Command::new("reynard-agent-integrate-herdr")
        .arg(&entry.id)
        .status()
        .is_ok_and(|s| s.success());
    if !ok {
        eprintln!("warning: Herdr integration failed for {}", entry.id);
    }
    let ok = Command::new("reynard-agent-account-dispatch")
        .arg(&entry.id)
        .status()
        .is_ok_and(|s| s.success());
    if !ok {
        eprintln!(
            "warning: account switching could not be set up for {}; run 'reynard-agent-account-dispatch {}' to retry",
            entry.id, entry.id
        );
    }
}

fn agent_removed(entry: &CatalogEntry) {
    let home = env::var("HOME").unwrap_or_default();
    let desktop = PathBuf::from(&home).join(format!(
        ".local/share/applications/reynard-agent-{}.desktop",
        entry.id
    ));
    let _ = fs::remove_file(desktop);
    let _ = Command::new("reynard-agent-account-dispatch")
        .arg(&entry.id)
        .status();
    if let Some(loc) = agent_location(&entry.id) {
        println!(
            "Another copy of {} is still installed at {}.",
            entry.display_name(),
            loc.display()
        );
    }
    let agent_file = PathBuf::from(&home).join(".config/reynard/defaults/agent");
    if let Ok(content) = fs::read_to_string(&agent_file)
        && content.lines().any(|l| l == entry.id)
    {
        let _ = fs::remove_file(agent_file);
    }
}

fn ensure_manager(entry: &CatalogEntry, quiet: bool) -> Result<(), i32> {
    use std::os::unix::fs::MetadataExt;
    match entry.manager.as_str() {
        "installer" => {
            let script = installers_dir().join(format!("{}.sh", entry.primary_ref()));
            let ok = fs::metadata(&script).is_ok_and(|m| m.is_file() && (m.mode() & 0o111) != 0);
            if !ok {
                if !quiet {
                    eprintln!(
                        "reynard-software: installer script missing for '{}'",
                        entry.id
                    );
                }
                return Err(2);
            }
            Ok(())
        }
        "brew" => {
            if env::current_dir()
                .ok()
                .and_then(|d| fs::read_dir(d).ok())
                .is_none()
                && let Ok(home) = env::var("HOME")
            {
                let _ = env::set_current_dir(home);
            }
            Ok(())
        }
        "mise" => {
            if find_in_path("mise").is_none() {
                if !quiet {
                    eprintln!(
                        "mise is required for {} but is not on PATH. It ships in the Reynard base image; reinstall the image or install mise from https://mise.jdx.dev first.",
                        entry.display_name()
                    );
                }
                return Err(3);
            }
            Ok(())
        }
        "flatpak" => {
            if find_in_path("flatpak").is_none() {
                if !quiet {
                    eprintln!("reynard-software: manager 'flatpak' is unavailable");
                }
                return Err(3);
            }
            Ok(())
        }
        other => {
            if !quiet {
                eprintln!("reynard-software: unsupported manager '{other}'");
            }
            Err(2)
        }
    }
}

fn image_installed_single(manifest: Option<&HashMap<String, Vec<String>>>, id: &str) -> bool {
    let Some(map) = manifest else {
        return false;
    };
    let Some(pkgs) = map.get(id) else {
        return false;
    };
    pkgs.iter()
        .any(|p| !p.is_empty() && rpm_installed_single(p))
}

fn status_own(
    entry: &CatalogEntry,
    flatpak_batch: Option<&HashSet<String>>,
    mise_batch: Option<&HashSet<String>>,
    quiet: bool,
) -> Result<String, i32> {
    if entry.agent {
        return Ok(agent_status(entry));
    }
    ensure_manager(entry, quiet)?;
    match entry.manager.as_str() {
        "flatpak" => {
            if let Some(batch) = flatpak_batch {
                if batch.contains(entry.primary_ref()) {
                    Ok("installed".to_string())
                } else {
                    Ok("not installed".to_string())
                }
            } else if let Some(scope) = flatpak_scope(entry.primary_ref()) {
                Ok(format!("installed ({scope})"))
            } else {
                Ok("not installed".to_string())
            }
        }
        "mise" => {
            let installed = if let Some(batch) = mise_batch {
                entry
                    .refs()
                    .iter()
                    .all(|r| batch.contains(&mise_tool_key(r)))
            } else {
                mise_installed_single(entry)
            };
            Ok(if installed {
                "installed (mise)".to_string()
            } else {
                "not installed".to_string()
            })
        }
        "brew" => {
            let prefix = env::var("HOMEBREW_PREFIX")
                .ok()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| "/home/linuxbrew/.linuxbrew".to_string());
            let opt = PathBuf::from(prefix).join("opt").join(entry.primary_ref());
            Ok(if opt.exists() {
                "installed (brew)".to_string()
            } else {
                "not installed".to_string()
            })
        }
        "installer" => {
            let script = installers_dir().join(format!("{}.sh", entry.primary_ref()));
            let code = Command::new(&script)
                .arg("detect")
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .map(|s| s.code().unwrap_or(1))
                .unwrap_or(1);
            if code == 0 {
                Ok("installed (installer)".to_string())
            } else if code == 3 {
                Err(3)
            } else {
                Ok("not installed".to_string())
            }
        }
        other => {
            if !quiet {
                eprintln!("reynard-software: unsupported manager '{other}'");
            }
            Err(2)
        }
    }
}

fn run_status(
    entry: &CatalogEntry,
    manifest: Option<&HashMap<String, Vec<String>>>,
    quiet: bool,
) -> Result<String, i32> {
    if image_installed_single(manifest, &entry.id) {
        return Ok("installed (image)".to_string());
    }
    status_own(entry, None, None, quiet)
}

fn run_install(entry: &CatalogEntry, manifest: Option<&HashMap<String, Vec<String>>>) -> i32 {
    if !entry.supports_op("install") {
        eprintln!("reynard-software: '{}' does not support install", entry.id);
        return 2;
    }
    if let Ok(state) = run_status(entry, manifest, true)
        && state.starts_with("installed")
    {
        println!("reynard-software: '{}' is already {state}", entry.id);
        return 0;
    }
    if entry.agent {
        let ok = Command::new("reynard-agent-cpu-supported")
            .arg(&entry.id)
            .status()
            .is_ok_and(|s| s.success());
        if !ok {
            return 1;
        }
    }
    if let Err(code) = ensure_manager(entry, false) {
        return code;
    }
    let code = match entry.manager.as_str() {
        "flatpak" => {
            let scope = flatpak_new_scope();
            let _ = flatpak_remote(
                scope,
                "flathub",
                "https://dl.flathub.org/repo/flathub.flatpakrepo",
            );
            if entry.remote() == "flatpark" {
                let rc = flatpak_remote(
                    scope,
                    "flatpark",
                    "https://dl.flatpark.org/flatpark.flatpakrepo",
                );
                if rc != 0 {
                    return 1;
                }
            }
            Command::new("flatpak")
                .args([
                    "install",
                    &format!("--{scope}"),
                    "-y",
                    entry.remote(),
                    entry.primary_ref(),
                ])
                .status()
                .map(|s| s.code().unwrap_or(1))
                .unwrap_or(1)
        }
        "mise" => mise_install(entry),
        "brew" => Command::new("brew")
            .args(["install", entry.primary_ref()])
            .status()
            .map(|s| s.code().unwrap_or(1))
            .unwrap_or(1),
        "installer" => {
            let script = installers_dir().join(format!("{}.sh", entry.primary_ref()));
            Command::new(script)
                .arg("install")
                .status()
                .map(|s| s.code().unwrap_or(1))
                .unwrap_or(1)
        }
        other => {
            eprintln!(
                "reynard-software: cannot install '{}' via '{other}'",
                entry.id
            );
            return 2;
        }
    };
    if code != 0 {
        return code;
    }
    let setup_rc = entry_setup(entry);
    if setup_rc != 0 {
        return setup_rc;
    }
    if entry.agent {
        agent_installed(entry);
    }
    0
}

fn run_remove(entry: &CatalogEntry, manifest: Option<&HashMap<String, Vec<String>>>) -> i32 {
    if !entry.supports_op("remove") {
        eprintln!("reynard-software: '{}' does not support remove", entry.id);
        return 2;
    }
    let in_image = image_installed_single(manifest, &entry.id);
    let own_state = status_own(entry, None, None, true).unwrap_or_default();
    if in_image && !own_state.starts_with("installed") {
        eprintln!(
            "reynard-software: '{}' is installed by the Reynard image and cannot be removed",
            entry.id
        );
        return 2;
    }
    if let Err(code) = ensure_manager(entry, false) {
        return code;
    }
    if in_image {
        eprintln!(
            "reynard-software: '{}' is also installed by the Reynard image; removing the {} copy leaves it in place",
            entry.id, entry.manager
        );
    }
    let mut flatpak_used_scope = "user";
    let code = match entry.manager.as_str() {
        "flatpak" => {
            let scope = flatpak_scope(entry.primary_ref()).unwrap_or("user");
            flatpak_used_scope = scope;
            // Never pass --delete-data so user app data is preserved across removals.
            Command::new("flatpak")
                .args([
                    "uninstall",
                    &format!("--{scope}"),
                    "-y",
                    entry.primary_ref(),
                ])
                .status()
                .map(|s| s.code().unwrap_or(1))
                .unwrap_or(1)
        }
        "mise" => mise_remove(entry),
        "brew" => Command::new("brew")
            .args(["uninstall", entry.primary_ref()])
            .status()
            .map(|s| s.code().unwrap_or(1))
            .unwrap_or(1),
        "installer" => {
            let script = installers_dir().join(format!("{}.sh", entry.primary_ref()));
            Command::new(script)
                .arg("remove")
                .status()
                .map(|s| s.code().unwrap_or(1))
                .unwrap_or(1)
        }
        other => {
            eprintln!(
                "reynard-software: cannot remove '{}' via '{other}'",
                entry.id
            );
            return 2;
        }
    };
    if code != 0 {
        return code;
    }
    if entry.manager == "flatpak" {
        flatpak_remove_unused(flatpak_used_scope);
    }
    if entry.agent {
        agent_removed(entry);
    }
    0
}

pub fn leftover_data(
    entry: &CatalogEntry,
    manifest: Option<&HashMap<String, Vec<String>>>,
) -> Vec<PathBuf> {
    let Ok(state) = run_status(entry, manifest, true) else {
        return Vec::new();
    };
    if state != "not installed" {
        return Vec::new();
    }
    let home = env::var("HOME").unwrap_or_default();
    let Ok(home_real) = fs::canonicalize(&home) else {
        return Vec::new();
    };
    let mut raw_paths: BTreeSet<String> = BTreeSet::new();
    match entry.manager.as_str() {
        "flatpak" => {
            raw_paths.insert(format!("{home}/.var/app/{}", entry.primary_ref()));
            for rel in &entry.data {
                raw_paths.insert(format!("{home}/{rel}"));
            }
        }
        "installer" => {
            let script = installers_dir().join(format!("{}.sh", entry.primary_ref()));
            if let Ok(out) = Command::new(script)
                .arg("data")
                .stdin(Stdio::null())
                .stderr(Stdio::null())
                .output()
            {
                for line in String::from_utf8_lossy(&out.stdout).lines() {
                    if !line.is_empty() {
                        raw_paths.insert(line.to_string());
                    }
                }
            }
        }
        _ => {}
    }

    let mut valid = Vec::new();
    for p in raw_paths {
        let pb = PathBuf::from(p);
        // Never let an installer target HOME, its ancestors or a top-level directory.
        let Ok(real) = pb.canonicalize() else {
            continue;
        };
        if !pb.is_absolute() || real.components().count() < 3 || home_real.starts_with(&real) {
            continue;
        }
        valid.push(pb);
    }
    valid
}

fn podman_volume_name(path: &Path) -> Option<String> {
    let s = path.to_string_lossy();
    let rest = s.strip_suffix("/_data")?;
    let idx = rest.find("/containers/storage/volumes/")?;
    let name = &rest[idx + "/containers/storage/volumes/".len()..];
    if name.is_empty() || name.contains('/') {
        None
    } else {
        Some(name.to_string())
    }
}

fn run_delete_data(entry: &CatalogEntry, manifest: Option<&HashMap<String, Vec<String>>>) -> i32 {
    let mut paths = leftover_data(entry, manifest);
    if paths.is_empty() {
        println!(
            "{} is installed, or left no data behind.",
            entry.display_name()
        );
        return 0;
    }
    // A Flatpak can still be using an extra catalog folder after its own
    // directory disappeared. Check every app before removing even a volume.
    let mut apps = BTreeSet::new();
    if entry.manager == "flatpak" {
        apps.insert(entry.primary_ref().to_owned());
    }
    let app_dir = PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".var/app");
    for path in &paths {
        if let Ok(relative) = path.strip_prefix(&app_dir)
            && let Some(app) = relative.iter().next().and_then(|part| part.to_str())
            && is_flatpak_app_id(app)
        {
            apps.insert(app.to_owned());
        }
    }
    if !apps.is_empty() {
        let output = Command::new("flatpak")
            .args(["ps", "--columns=application"])
            .stdin(Stdio::null())
            .output();
        let Some(output) = output.ok().filter(|o| o.status.success()) else {
            eprintln!(
                "error: could not check whether {} is running.",
                entry.display_name()
            );
            return 1;
        };
        if String::from_utf8_lossy(&output.stdout)
            .lines()
            .any(|line| apps.contains(line.trim()))
        {
            eprintln!(
                "error: {} is still running. Close it, then try again.",
                entry.display_name()
            );
            return 1;
        }
    }

    let volumes: Vec<String> = paths.iter().filter_map(|p| podman_volume_name(p)).collect();
    if !volumes.is_empty() {
        let ok = Command::new("podman")
            .args(["volume", "rm"])
            .args(&volumes)
            .stdout(Stdio::null())
            .status()
            .is_ok_and(|s| s.success());
        if !ok {
            return 1;
        }
        paths.retain(|path| podman_volume_name(path).is_none() && path.exists());
    }

    let mut status = 0;
    for path in &paths {
        if fs::remove_dir_all(path).is_err() && fs::remove_file(path).is_err() {
            status = 1;
        }
    }
    for app in &apps {
        let _ = Command::new("flatpak")
            .args(["permission-reset", app])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .status();
    }
    status
}

fn offer_delete_data(entry: &CatalogEntry, manifest: Option<&HashMap<String, Vec<String>>>) {
    if !io::stdin().is_terminal() || !io::stdout().is_terminal() {
        return;
    }
    let paths = leftover_data(entry, manifest);
    if paths.is_empty() {
        return;
    }
    let uses_volume = paths
        .iter()
        .any(|p| p.to_string_lossy().contains("/containers/storage/volumes/"));
    let mut cmd = if uses_volume {
        let mut c = Command::new("podman");
        c.args(["unshare", "du", "-shc", "--"]);
        c
    } else {
        let mut c = Command::new("du");
        c.args(["-shc", "--"]);
        c
    };
    cmd.args(&paths).stdin(Stdio::null()).stderr(Stdio::null());
    let size = cmd
        .output()
        .ok()
        .and_then(|o| {
            String::from_utf8_lossy(&o.stdout)
                .lines()
                .last()
                .and_then(|l| l.split('\t').next())
                .map(|s| s.to_string())
        })
        .unwrap_or_default();
    let affirmative = tr("remove.deleteData", &[]);
    let negative = tr("remove.keepData", &[]);
    let question = tr("remove.dataQuestion", &[entry.display_name(), &size]);
    let confirmed = Command::new("gum")
        .args([
            "confirm",
            "--default=false",
            "--affirmative",
            &affirmative,
            "--negative",
            &negative,
            &question,
        ])
        .status()
        .is_ok_and(|s| s.success());
    if confirmed {
        let _ = with_lock(|| run_delete_data(entry, manifest));
    }
}

fn run_installed(catalog: &[CatalogEntry], args: &[String]) -> i32 {
    let (shipped, ids) = if args.first().map(|s| s.as_str()) == Some("--shipped") {
        (true, &args[1..])
    } else {
        (false, args)
    };
    let id_set: HashSet<&str> = ids.iter().map(|s| s.as_str()).collect();
    let selected: Vec<&CatalogEntry> = catalog
        .iter()
        .filter(|e| id_set.contains(e.id.as_str()))
        .collect();
    if selected.is_empty() {
        return 0;
    }

    // Fetch Flatpak list, mise JSON, and RPM manifest batch concurrently once each.
    let manifest = load_image_manifest();
    let (flatpak_apps, mise_tools) = thread::scope(|s| {
        let fh = s.spawn(|| {
            let mut apps = HashSet::new();
            if let Ok(out) = Command::new("flatpak")
                .args(["list", "--columns=application"])
                .stdin(Stdio::null())
                .stderr(Stdio::null())
                .output()
            {
                for line in String::from_utf8_lossy(&out.stdout).lines() {
                    let t = line.trim();
                    if !t.is_empty() {
                        apps.insert(t.to_string());
                    }
                }
            }
            apps
        });
        let mh = s.spawn(|| {
            let mut tools = HashSet::new();
            if let Ok(out) = Command::new("mise")
                .args(["ls", "--installed", "--json"])
                .stdin(Stdio::null())
                .stderr(Stdio::null())
                .output()
                && let Ok(val) = serde_json::from_slice::<serde_json::Value>(&out.stdout)
                && let Some(obj) = val.as_object()
            {
                for (key, entries) in obj {
                    let installed = entries.as_array().is_some_and(|arr| {
                        arr.iter().any(|v| {
                            v.get("installed")
                                .and_then(|b| b.as_bool())
                                .unwrap_or(false)
                        })
                    });
                    if installed {
                        tools.insert(key.clone());
                    }
                }
            }
            tools
        });
        (fh.join().unwrap_or_default(), mh.join().unwrap_or_default())
    });

    let mut image_pkgs_to_query: Vec<String> = Vec::new();
    if let Some(m) = &manifest {
        for entry in &selected {
            if let Some(pkgs) = m.get(&entry.id) {
                image_pkgs_to_query.extend(pkgs.iter().cloned());
            }
        }
    }
    let installed_rpms = rpm_installed_batch(&image_pkgs_to_query);
    let image_has = |id: &str| -> bool {
        manifest
            .as_ref()
            .and_then(|m| m.get(id))
            .is_some_and(|pkgs| pkgs.iter().any(|p| installed_rpms.contains(p)))
    };

    // Bounded worker pool (max 8 concurrent entries).
    let output_lines: Mutex<Vec<String>> = Mutex::new(Vec::new());
    for chunk in selected.chunks(8) {
        thread::scope(|s| {
            for entry in chunk {
                let fp = &flatpak_apps;
                let mt = &mise_tools;
                let lines = &output_lines;
                s.spawn(move || {
                    let img = image_has(&entry.id);
                    let own = status_own(entry, Some(fp), Some(mt), true).ok();
                    let is_installed =
                        img || own.as_deref().is_some_and(|st| st.starts_with("installed"));
                    let mut local = Vec::new();
                    if is_installed {
                        local.push(entry.id.clone());
                    }
                    if shipped && img {
                        local.push(format!("shipped:{}", entry.id));
                        if own.as_deref().is_some_and(|st| st.starts_with("installed")) {
                            local.push(format!("own:{}", entry.id));
                        }
                    }
                    if !local.is_empty()
                        && let Ok(mut guard) = lines.lock()
                    {
                        guard.extend(local);
                    }
                });
            }
        });
    }

    if let Ok(guard) = output_lines.lock() {
        for line in guard.iter() {
            println!("{line}");
        }
    }
    0
}

fn run_list(catalog: &[CatalogEntry]) -> i32 {
    let manifest = load_image_manifest();
    for entry in catalog {
        let state = run_status(entry, manifest.as_ref(), true)
            .unwrap_or_else(|_| "unavailable".to_string());
        println!(
            "{}\t{}\t{}\t{state}",
            entry.id,
            entry.display_name(),
            entry.manager
        );
    }
    0
}

pub fn run(args: &[String]) -> i32 {
    let Some(cmd) = args.first().map(|s| s.as_str()) else {
        usage();
        return 1;
    };
    if matches!(cmd, "-h" | "--help") {
        usage();
        return 0;
    }

    let catalog = match load_catalog() {
        Ok(c) => c,
        Err(msg) => {
            eprintln!("{msg}");
            return 1;
        }
    };
    let manifest = load_image_manifest();

    match cmd {
        "list" => {
            if args.len() != 1 {
                usage();
                return 1;
            }
            run_list(&catalog)
        }
        "installed" => run_installed(&catalog, &args[1..]),
        "install" | "remove" => {
            if args.len() < 2 {
                usage();
                return 1;
            }
            let ids = &args[1..];
            // Validate all entries up front so a typo changes nothing.
            let mut entries = Vec::with_capacity(ids.len());
            for id in ids {
                match lookup_entry(&catalog, id, cmd) {
                    Ok(e) => entries.push(e),
                    Err(code) => return code,
                }
            }
            let mut failed = 0;
            for entry in &entries {
                let status = with_lock(|| {
                    if cmd == "install" {
                        run_install(entry, manifest.as_ref())
                    } else {
                        run_remove(entry, manifest.as_ref())
                    }
                });
                if status != 0 {
                    failed = status;
                } else if cmd == "remove" {
                    offer_delete_data(entry, manifest.as_ref());
                }
            }
            failed
        }
        "status" | "data" | "delete-data" => {
            if args.len() != 2 {
                usage();
                return 1;
            }
            let entry = match lookup_entry(&catalog, &args[1], cmd) {
                Ok(e) => e,
                Err(code) => return code,
            };
            match cmd {
                "status" => match run_status(&entry, manifest.as_ref(), false) {
                    Ok(st) => {
                        println!("{st}");
                        0
                    }
                    Err(code) => code,
                },
                "data" => {
                    for p in leftover_data(&entry, manifest.as_ref()) {
                        println!("{}", p.display());
                    }
                    0
                }
                "delete-data" => with_lock(|| run_delete_data(&entry, manifest.as_ref())),
                _ => unreachable!(),
            }
        }
        "detect" => {
            if args.len() != 2 {
                usage();
                return 1;
            }
            let entry = match lookup_entry(&catalog, &args[1], cmd) {
                Ok(e) => e,
                Err(code) => return code,
            };
            match run_status(&entry, manifest.as_ref(), false) {
                Ok(st) => {
                    if st.starts_with("installed") {
                        0
                    } else {
                        1
                    }
                }
                Err(code) => code,
            }
        }
        _ => {
            usage();
            1
        }
    }
}
