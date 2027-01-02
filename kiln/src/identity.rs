use crate::error::{KilnError, Result};
use crate::fs_util::{read_regular_string, sha256_bytes};
use rustix::process::geteuid;
use serde::{Deserialize, Serialize};
use std::fmt;
use std::path::{Path, PathBuf};
use std::process::Command;

pub const REGISTRY_NS: &str = "ghcr.io/reynard-linux";
pub const BUILD_METADATA_FILE: &str = "/usr/share/reynard/image/build.json";

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Edition {
    Sx,
    Gx,
    Dx,
}

impl Edition {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Sx => "sx",
            Self::Gx => "gx",
            Self::Dx => "dx",
        }
    }

    pub fn parse(s: &str) -> Result<Self> {
        match s {
            "sx" => Ok(Self::Sx),
            "gx" => Ok(Self::Gx),
            "dx" => Ok(Self::Dx),
            other => Err(KilnError::invalid(format!("Unknown edition: {other}"))),
        }
    }
}

impl fmt::Display for Edition {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "lowercase")]
pub enum Channel {
    #[default]
    Stable,
    Latest,
    Dev,
}

impl Channel {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Stable => "stable",
            Self::Latest => "latest",
            Self::Dev => "dev",
        }
    }

    pub fn parse(s: &str) -> Result<Self> {
        match s {
            "stable" => Ok(Self::Stable),
            "latest" => Ok(Self::Latest),
            "dev" => Ok(Self::Dev),
            other => Err(KilnError::invalid(format!(
                "Unknown channel '{other}'; expected stable, latest, or dev."
            ))),
        }
    }
}

impl fmt::Display for Channel {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.as_str())
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PackageList {
    pub version: u32,
    pub add: Vec<String>,
    pub remove: Vec<String>,
}

impl Default for PackageList {
    fn default() -> Self {
        Self {
            version: 1,
            add: Vec::new(),
            remove: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BuildMetadata {
    pub version: u32,
    pub channel: String,
    pub edition: String,
    #[serde(default)]
    pub nvidia: bool,
    #[serde(default)]
    pub upstream_repo: String,
    #[serde(default)]
    pub release_digest: String,
    #[serde(default)]
    pub base_digest: String,
    #[serde(default)]
    pub builder_version: u32,
    #[serde(default)]
    pub customization_mode: String,
    #[serde(default)]
    pub customization_fingerprint: String,
    #[serde(default)]
    pub input_fingerprint: String,
    #[serde(default)]
    pub packages: PackageList,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub source_revision: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub source_fingerprint: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CurrentIdentity {
    pub source: String,
    pub local: bool,
    pub edition: String,
    pub nvidia: bool,
    pub channel: String,
    pub upstream_repo: String,
    pub release_digest: String,
    pub base_digest: String,
    pub source_revision: String,
    pub source_fingerprint: String,
    pub customization_mode: String,
    pub customization_fingerprint: String,
    pub packages: PackageList,
    pub raw_ref: String,
    pub docker_ref: String,
}

pub fn image_repo(edition: Edition, nvidia: bool) -> String {
    format!(
        "{REGISTRY_NS}/reynard-{}{}",
        edition.as_str(),
        if nvidia { "-nvidia" } else { "" }
    )
}

pub fn image_ref(edition: Edition, nvidia: bool, digest: Option<&str>, tag: &str) -> Result<String> {
    let repo = image_repo(edition, nvidia);
    if let Some(d) = digest {
        if !is_sha256_digest(d) {
            return Err(KilnError::invalid(format!("Invalid digest: {d}")));
        }
        Ok(format!("{repo}@{d}"))
    } else {
        Ok(format!("{repo}:{tag}"))
    }
}

pub fn is_sha256_digest(d: &str) -> bool {
    d.len() == 71
        && d.starts_with("sha256:")
        && d[7..].bytes().all(|b| b.is_ascii_hexdigit() && !b.is_ascii_uppercase())
}

pub fn parse_edition_from_ref(reference: &str) -> (String, bool) {
    let tail = reference.rsplit('/').next().unwrap_or(reference);
    let base = tail.split([':', '@']).next().unwrap_or(tail);
    let (name, nvidia) = match base.strip_suffix("-nvidia") {
        Some(stripped) => (stripped, true),
        None => (base, false),
    };
    match name {
        "reynard-sx" => ("sx".to_string(), nvidia),
        "reynard-gx" => ("gx".to_string(), nvidia),
        "reynard-dx" => ("dx".to_string(), nvidia),
        _ => ("unknown".to_string(), false),
    }
}

pub fn normalize_registry_ref(raw_ref: &str) -> String {
    let mut reference = if let Some(s) = raw_ref.strip_prefix("ostree-unverified-registry:") {
        format!("docker://{s}")
    } else if let Some(s) = raw_ref.strip_prefix("ostree-image-signed:docker://") {
        format!("docker://{s}")
    } else if let Some(s) = raw_ref.strip_prefix("ostree-unverified-image:docker://") {
        format!("docker://{s}")
    } else {
        return String::new();
    };
    let tail = reference
        .strip_prefix("docker://")
        .unwrap_or(&reference)
        .rsplit('/')
        .next()
        .unwrap_or("");
    if !tail.contains(':') && !tail.contains('@') {
        reference.push_str(":latest");
    }
    reference
}

pub fn customization_fingerprint(packages: &PackageList) -> String {
    let mut add = packages.add.clone();
    add.sort();
    add.dedup();
    let mut remove = packages.remove.clone();
    remove.sort();
    remove.dedup();
    // Canonical compact JSON matching Part I Phase 5 key order ("add","remove","version").
    let canonical = serde_json::json!({
        "add": add,
        "remove": remove,
        "version": 1
    });
    let s = serde_json::to_string(&canonical).unwrap_or_default();
    sha256_bytes(s.as_bytes())
}

pub fn read_build_metadata(path: &Path) -> Result<Option<BuildMetadata>> {
    if !path.exists() && path.symlink_metadata().is_err() {
        return Ok(None);
    }
    let raw = read_regular_string(path)
        .map_err(|e| KilnError::corrupt(format!("{e} Roll back or rebuild.")))?;
    let meta: BuildMetadata = serde_json::from_str(&raw).map_err(|e| {
        KilnError::corrupt(format!(
            "Malformed local build metadata in {}: {e}. Roll back or rebuild.",
            path.display()
        ))
    })?;
    if meta.version != 1 {
        return Err(KilnError::corrupt(format!(
            "Unsupported schema in {}. Roll back or rebuild.",
            path.display()
        )));
    }
    Ok(Some(meta))
}

pub fn read_booted_origin(ostree_root: Option<&Path>) -> (String, String) {
    let env_root = if !geteuid().is_root() {
        std::env::var_os("REYNARD_OSTREE_ROOT").map(PathBuf::from)
    } else {
        None
    };
    let root = ostree_root
        .map(PathBuf::from)
        .or(env_root)
        .unwrap_or_else(|| PathBuf::from("/sysroot/ostree"));

    let Ok(output) = Command::new("ostree")
        .args(["admin", "status", "--json"])
        .output()
    else {
        return (String::new(), String::new());
    };
    if !output.status.success() {
        return (String::new(), String::new());
    }
    let Ok(val) = serde_json::from_slice::<serde_json::Value>(&output.stdout) else {
        return (String::new(), String::new());
    };
    let Some(deps) = val.get("deployments").and_then(|d| d.as_array()) else {
        return (String::new(), String::new());
    };
    let Some(booted) = deps
        .iter()
        .find(|d| d.get("booted").and_then(|b| b.as_bool()) == Some(true))
    else {
        return (String::new(), String::new());
    };
    let stateroot = booted.get("stateroot").and_then(|s| s.as_str()).unwrap_or("");
    let checksum = booted.get("checksum").and_then(|s| s.as_str()).unwrap_or("");
    let serial = booted.get("serial").and_then(|s| s.as_i64()).unwrap_or(0);
    let rel = format!("{stateroot}/deploy/{checksum}.{serial}");
    let origin_path = root.join("deploy").join(format!("{rel}.origin"));
    let mut raw_ref = String::new();
    if let Ok(text) = std::fs::read_to_string(origin_path) {
        for line in text.lines() {
            if let Some(rest) = line.strip_prefix("container-image-reference=") {
                raw_ref = rest.trim().to_string();
                break;
            }
        }
    }
    (raw_ref, rel)
}

pub fn effective_metadata_path() -> PathBuf {
    if !geteuid().is_root()
        && let Some(p) = std::env::var_os("REYNARD_BUILD_METADATA_FILE")
    {
        return PathBuf::from(p);
    }
    PathBuf::from(BUILD_METADATA_FILE)
}

pub fn current_identity(metadata_path: &Path, ostree_root: Option<&Path>) -> Result<CurrentIdentity> {
    let (raw_ref, _) = read_booted_origin(ostree_root);
    let local_origin = raw_ref.contains("containers-storage:");
    if let Some(meta) = read_build_metadata(metadata_path)? {
        let edition = match Edition::parse(&meta.edition) {
            Ok(e) => e.as_str().to_string(),
            Err(_) => "unknown".to_string(),
        };
        let upstream_repo = if !meta.upstream_repo.is_empty() {
            meta.upstream_repo
        } else if let Ok(ed) = Edition::parse(&edition) {
            image_repo(ed, meta.nvidia)
        } else {
            String::new()
        };
        let docker_ref = if !upstream_repo.is_empty() {
            format!("docker://{upstream_repo}:latest")
        } else {
            String::new()
        };
        let customization_mode = if meta.customization_mode.is_empty() {
            "list".to_string()
        } else {
            meta.customization_mode
        };
        return Ok(CurrentIdentity {
            source: "build.json".to_string(),
            local: true,
            edition,
            nvidia: meta.nvidia,
            channel: if meta.channel.is_empty() {
                "stable".to_string()
            } else {
                meta.channel
            },
            upstream_repo,
            release_digest: meta.release_digest,
            base_digest: meta.base_digest,
            source_revision: meta.source_revision,
            source_fingerprint: meta.source_fingerprint,
            customization_mode,
            customization_fingerprint: meta.customization_fingerprint,
            packages: meta.packages,
            raw_ref,
            docker_ref,
        });
    }
    let (edition, nvidia) = parse_edition_from_ref(&raw_ref);
    let upstream_repo = Edition::parse(&edition)
        .map(|ed| image_repo(ed, nvidia))
        .unwrap_or_default();
    let docker_ref = normalize_registry_ref(&raw_ref);
    Ok(CurrentIdentity {
        source: "origin".to_string(),
        local: local_origin,
        edition,
        nvidia,
        channel: "stable".to_string(),
        upstream_repo,
        release_digest: String::new(),
        base_digest: String::new(),
        source_revision: String::new(),
        source_fingerprint: String::new(),
        customization_mode: "plain".to_string(),
        customization_fingerprint: String::new(),
        packages: PackageList::default(),
        raw_ref,
        docker_ref,
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::tempdir;

    #[test]
    fn six_refs_and_digests() {
        for ed in [Edition::Sx, Edition::Gx, Edition::Dx] {
            for nv in [false, true] {
                let r = image_ref(ed, nv, None, "latest").unwrap();
                assert!(r.starts_with("ghcr.io/reynard-linux/reynard-"));
                assert_eq!(parse_edition_from_ref(&r), (ed.as_str().to_string(), nv));
            }
        }
        let d = format!("sha256:{}", "a".repeat(64));
        assert!(image_ref(Edition::Sx, false, Some(&d), "latest").unwrap().ends_with(&d));
        assert!(image_ref(Edition::Sx, false, Some("sha256:bad"), "latest").is_err());
    }

    #[test]
    fn metadata_precedence_and_corruption() {
        let dir = tempdir().unwrap();
        let meta = dir.path().join("build.json");
        std::fs::write(
            &meta,
            r#"{"version":1,"channel":"stable","edition":"gx","nvidia":true,"releaseDigest":"sha256:1111"}"#,
        )
        .unwrap();
        let cur = current_identity(&meta, Some(dir.path())).unwrap();
        assert_eq!(cur.source, "build.json");
        assert_eq!(cur.edition, "gx");
        assert!(cur.nvidia);

        std::fs::write(&meta, "{broken").unwrap();
        let err = current_identity(&meta, Some(dir.path())).unwrap_err();
        assert_eq!(err.exit_code(), 2);
    }

    #[test]
    fn normalize_origin_refs() {
        assert_eq!(
            normalize_registry_ref("ostree-image-signed:docker://ghcr.io/reynard-linux/reynard-sx:latest"),
            "docker://ghcr.io/reynard-linux/reynard-sx:latest"
        );
        assert_eq!(
            normalize_registry_ref("ostree-unverified-image:containers-storage:localhost/reynard-build/sx-1"),
            ""
        );
    }
}
