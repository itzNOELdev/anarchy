use std::collections::{HashMap, HashSet};
use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

use regex::Regex;
use serde::Deserialize;

#[derive(Debug, Clone, Deserialize)]
#[serde(untagged)]
pub enum RefValue {
    One(String),
    Many(Vec<String>),
}

impl RefValue {
    pub fn as_list(&self) -> Vec<String> {
        match self {
            RefValue::One(s) => vec![s.clone()],
            RefValue::Many(v) => v.clone(),
        }
    }

    pub fn first_str(&self) -> &str {
        match self {
            RefValue::One(s) => s.as_str(),
            RefValue::Many(v) => v.first().map(|s| s.as_str()).unwrap_or(""),
        }
    }
}

#[derive(Debug, Clone, Deserialize)]
pub struct CatalogEntry {
    pub id: String,
    #[serde(default)]
    pub name: Option<String>,
    pub manager: String,
    #[serde(rename = "ref", default)]
    pub ref_val: Option<RefValue>,
    #[serde(default)]
    pub operations: Vec<String>,
    #[serde(default)]
    pub requires: Vec<String>,
    #[serde(default)]
    pub setup: Vec<String>,
    #[serde(default)]
    pub data: Vec<String>,
    #[serde(default)]
    pub agent: bool,
    #[serde(default)]
    pub remote: Option<String>,
    #[serde(default)]
    pub edition: Option<String>,
    #[serde(rename = "with", default)]
    pub companion: Option<String>,
    #[serde(default)]
    pub terminal: bool,
}

impl CatalogEntry {
    pub fn display_name(&self) -> &str {
        self.name.as_deref().unwrap_or(&self.id)
    }

    pub fn refs(&self) -> Vec<String> {
        match &self.ref_val {
            Some(rv) => rv.as_list(),
            None => vec![self.id.clone()],
        }
    }

    pub fn primary_ref(&self) -> &str {
        match &self.ref_val {
            Some(rv) => rv.first_str(),
            None => &self.id,
        }
    }

    pub fn remote(&self) -> &str {
        self.remote.as_deref().unwrap_or("flathub")
    }

    pub fn supports_op(&self, op: &str) -> bool {
        self.operations.iter().any(|o| o == op)
    }

    pub fn flatpak_fallback(id: &str, name: Option<&str>) -> Self {
        Self {
            id: id.to_string(),
            name: Some(name.filter(|s| !s.is_empty()).unwrap_or(id).to_string()),
            manager: "flatpak".to_string(),
            ref_val: Some(RefValue::One(id.to_string())),
            operations: vec!["remove".to_string()],
            requires: Vec::new(),
            setup: Vec::new(),
            data: Vec::new(),
            agent: false,
            remote: Some("flathub".to_string()),
            edition: None,
            companion: None,
            terminal: false,
        }
    }
}

pub fn is_flatpak_app_id(id: &str) -> bool {
    static RE: std::sync::LazyLock<Regex> = std::sync::LazyLock::new(|| {
        Regex::new(r"^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z0-9_-]+){2,}$").unwrap()
    });
    RE.is_match(id)
}

pub fn catalog_path() -> Result<PathBuf, String> {
    if let Ok(p) = env::var("REYNARD_SOFTWARE_CATALOG")
        && !p.is_empty()
    {
        return Ok(PathBuf::from(p));
    }
    let reynard_path = env::var("REYNARD_PATH").expect("REYNARD_PATH");
    Ok(PathBuf::from(reynard_path).join("default/reynard/software.json"))
}

pub fn installers_dir() -> PathBuf {
    if let Ok(p) = env::var("REYNARD_SOFTWARE_INSTALLERS_DIR")
        && !p.is_empty()
    {
        return PathBuf::from(p);
    }
    let reynard_path = env::var("REYNARD_PATH").expect("REYNARD_PATH");
    PathBuf::from(reynard_path).join("default/reynard/installers")
}

pub fn load_catalog() -> Result<Vec<CatalogEntry>, String> {
    let path = catalog_path()?;
    if !path.is_file() {
        return Err(format!(
            "reynard-software: catalog not found at {}",
            path.display()
        ));
    }
    let content = fs::read_to_string(&path)
        .map_err(|e| format!("reynard-software: failed to read {}: {e}", path.display()))?;
    serde_json::from_str(&content).map_err(|e| {
        format!(
            "reynard-software: invalid catalog JSON at {}: {e}",
            path.display()
        )
    })
}

pub fn image_software_manifest_path() -> Option<PathBuf> {
    let reynard_path = env::var("REYNARD_PATH").unwrap_or_default();
    let mut candidates = Vec::new();
    if let Ok(p) = env::var("REYNARD_IMAGE_SOFTWARE_MANIFEST")
        && !p.is_empty()
    {
        candidates.push(PathBuf::from(p));
    }
    if !reynard_path.is_empty() {
        candidates.push(PathBuf::from(&reynard_path).join("image-software.json"));
    }
    candidates.push(PathBuf::from("/usr/share/reynard/image-software.json"));
    candidates.into_iter().find(|p| p.is_file())
}

pub fn load_image_manifest() -> Option<HashMap<String, Vec<String>>> {
    let path = image_software_manifest_path()?;
    let text = fs::read_to_string(path).ok()?;
    serde_json::from_str(&text).ok()
}

pub fn rpm_installed_single(pkg: &str) -> bool {
    Command::new("rpm")
        .args(["-q", "--quiet", pkg])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .is_ok_and(|s| s.success())
}

pub fn rpm_installed_batch(packages: &[String]) -> HashSet<String> {
    let mut out = HashSet::new();
    if packages.is_empty() {
        return out;
    }
    let result = Command::new("rpm")
        .args(["-q", "--qf", "%{NAME}\n"])
        .args(packages)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output();
    if let Ok(output) = result {
        for line in String::from_utf8_lossy(&output.stdout).lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() {
                out.insert(trimmed.to_string());
            }
        }
    }
    out
}

/// Extract tool key name from a mise ref, preserving scoped `@` refs
/// (e.g. `npm:@deepseek-ai/dsh@1.0` -> `npm:@deepseek-ai/dsh`) and stripping
/// bracket options (e.g. `amp[prerelease=true]@latest` -> `amp`).
pub fn mise_tool_key(ref_str: &str) -> String {
    if let Some((prefix, suffix)) = ref_str.rsplit_once('@')
        && !prefix.is_empty()
        && !suffix.contains('/')
        && !prefix.ends_with(':')
    {
        return prefix.split('[').next().unwrap_or(prefix).to_string();
    }
    ref_str.to_string()
}

pub fn mise_tool_pinned(tool: &str) -> bool {
    let home = env::var("HOME").unwrap_or_default();
    let xdg_cfg = env::var("XDG_CONFIG_HOME")
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("{home}/.config"));
    let cwd = env::current_dir().unwrap_or_else(|_| PathBuf::from("."));
    let configs = [
        PathBuf::from(xdg_cfg).join("mise/config.toml"),
        cwd.join("mise.toml"),
        cwd.join(".mise.toml"),
    ];
    for file in &configs {
        if mise_file_pins_tool(file, tool) {
            return true;
        }
    }
    false
}

pub fn mise_file_pins_tool(file: &Path, tool: &str) -> bool {
    let Ok(content) = fs::read_to_string(file) else {
        return false;
    };
    let mut in_tools = false;
    for raw_line in content.lines() {
        if raw_line.starts_with("[tools]") {
            in_tools = true;
            continue;
        }
        if raw_line.starts_with('[') {
            in_tools = false;
            continue;
        }
        if !in_tools {
            continue;
        }
        let line = raw_line.split('#').next().unwrap_or("");
        let trimmed = line.trim_start();
        if let Some((key_part, val_part)) = trimmed.split_once('=') {
            if val_part.trim().is_empty() {
                continue;
            }
            let key = key_part.trim().trim_matches('"');
            if !key.is_empty() && !key.contains(' ') && key == tool {
                return true;
            }
        }
    }
    false
}

pub fn find_in_path(name: &str) -> Option<PathBuf> {
    find_all_in_path(name).into_iter().next()
}

pub fn find_all_in_path(name: &str) -> Vec<PathBuf> {
    use std::os::unix::fs::MetadataExt;
    let mut found = Vec::new();
    let Some(path_var) = env::var_os("PATH") else {
        return found;
    };
    for dir in env::split_paths(&path_var) {
        let candidate = dir.join(name);
        if let Ok(meta) = fs::metadata(&candidate)
            && meta.is_file()
            && (meta.mode() & 0o111) != 0
        {
            found.push(candidate);
        }
    }
    found
}
