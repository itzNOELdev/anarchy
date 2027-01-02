use crate::error::{KilnError, Result};
use crate::fs_util::{
    atomic_write_bytes, file_digest_or_absent, sha256_bytes, sync_dir, write_exclusive_bytes,
};
use crate::identity::PackageList;
use crate::packages::{read_packages_list, render_dnf_steps};
use rustix::process::geteuid;
use serde::Serialize;
use std::fs;
use std::path::{Path, PathBuf};

pub const CONTAINERFILE: &str = "/etc/reynard/image/Containerfile";
pub const CONTAINERFILE_OFF: &str = "/etc/reynard/image/Containerfile.off";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CustomState {
    None,
    Custom,
    Off,
}

impl CustomState {
    pub const fn as_str(self) -> &'static str {
        match self {
            Self::None => "none",
            Self::Custom => "custom",
            Self::Off => "off",
        }
    }
}

pub fn effective_paths() -> (PathBuf, PathBuf) {
    if !geteuid().is_root() {
        let cf = std::env::var_os("REYNARD_CONTAINERFILE")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(CONTAINERFILE));
        let off = std::env::var_os("REYNARD_CONTAINERFILE_OFF")
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(CONTAINERFILE_OFF));
        (cf, off)
    } else {
        (PathBuf::from(CONTAINERFILE), PathBuf::from(CONTAINERFILE_OFF))
    }
}

pub fn mode_status(cf: &Path, cf_off: &Path) -> Result<CustomState> {
    let on_meta = fs::symlink_metadata(cf).ok();
    let off_meta = fs::symlink_metadata(cf_off).ok();
    if on_meta.is_some() && off_meta.is_some() {
        return Err(KilnError::ambiguous(format!(
            "Both {} and {} exist. Move or remove one manually so Reynard does not overwrite either file.",
            cf.display(),
            cf_off.display()
        )));
    }
    if let Some(m) = on_meta {
        if m.file_type().is_symlink() || !m.file_type().is_file() {
            return Err(KilnError::corrupt(format!(
                "{} must be a regular file.",
                cf.display()
            )));
        }
        return Ok(CustomState::Custom);
    }
    if let Some(m) = off_meta {
        if m.file_type().is_symlink() || !m.file_type().is_file() {
            return Err(KilnError::corrupt(format!(
                "{} must be a regular file.",
                cf_off.display()
            )));
        }
        return Ok(CustomState::Off);
    }
    Ok(CustomState::None)
}

pub fn render_starter_containerfile(packages: &PackageList) -> String {
    let steps = render_dnf_steps(packages);
    let changes_block = if steps.is_empty() {
        "# RUN dnf -y install htop".to_string()
    } else {
        steps.join("\n")
    };
    format!(
        "# Reynard fills this in: the tested image on Stable, the one built here otherwise.\n\
ARG REYNARD_IMAGE\n\
FROM ${{REYNARD_IMAGE}}\n\
\n\
# The repositories Reynard is built with, for this build only. Without the #, dnf\n\
# finds their packages too; conflicts between them are yours to sort out.\n\
# RUN cp -r /usr/share/reynard/image/repos/. /etc/\n\
\n\
# Your changes go here.\n\
{changes_block}\n\
\n\
RUN bootc container lint\n"
    )
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CustomStatus {
    pub state: String,
    pub path: String,
    pub off_path: String,
    pub sha256: String,
}

pub fn custom_status(cf: &Path, cf_off: &Path) -> Result<CustomStatus> {
    let state = mode_status(cf, cf_off)?;
    let sha = match state {
        CustomState::Custom => file_digest_or_absent(cf)?,
        CustomState::Off => file_digest_or_absent(cf_off)?,
        CustomState::None => "absent".to_string(),
    };
    Ok(CustomStatus {
        state: state.as_str().to_string(),
        path: cf.to_string_lossy().to_string(),
        off_path: cf_off.to_string_lossy().to_string(),
        sha256: sha,
    })
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CreateResult {
    pub state: String,
    pub path: String,
    pub carried_add: Vec<String>,
    pub carried_remove: Vec<String>,
    pub sha256: String,
}

pub fn create_exclusive(pkg_path: &Path, cf: &Path, cf_off: &Path) -> Result<CreateResult> {
    match mode_status(cf, cf_off)? {
        CustomState::Custom => {
            return Err(KilnError::conflict(format!(
                "{} already exists; refusing to regenerate it.",
                cf.display()
            )));
        }
        CustomState::Off => {
            return Err(KilnError::conflict(format!(
                "Saved inactive recipe exists at {}; re-enable it to restore unchanged.",
                cf_off.display()
            )));
        }
        CustomState::None => {}
    }
    let packages = read_packages_list(pkg_path)?;
    let content = render_starter_containerfile(&packages);
    let bytes = content.as_bytes();
    write_exclusive_bytes(cf, bytes, 0o644)?;
    Ok(CreateResult {
        state: "created".to_string(),
        path: cf.to_string_lossy().to_string(),
        carried_add: packages.add,
        carried_remove: packages.remove,
        sha256: sha256_bytes(bytes),
    })
}

pub fn commit_content(new_bytes: &[u8], expected_sha256: &str, cf: &Path, cf_off: &Path) -> Result<String> {
    if mode_status(cf, cf_off)? == CustomState::Off {
        return Err(KilnError::conflict(format!(
            "Custom mode is off ({} exists); re-enable it before editing.",
            cf_off.display()
        )));
    }
    let current = file_digest_or_absent(cf)?;
    if current != expected_sha256 {
        return Err(KilnError::conflict(format!(
            "{} was modified concurrently (expected {}, found {}). Re-run 'reynard image custom' to review the latest file.",
            cf.display(),
            &expected_sha256[..expected_sha256.len().min(12)],
            &current[..current.len().min(12)],
        )));
    }
    if new_bytes.iter().all(|b| b.is_ascii_whitespace()) {
        return Err(KilnError::invalid("Refusing to save an empty Containerfile."));
    }
    atomic_write_bytes(cf, new_bytes, 0o644)?;
    Ok(sha256_bytes(new_bytes))
}

pub fn disable_custom(cf: &Path, cf_off: &Path) -> Result<&'static str> {
    match mode_status(cf, cf_off)? {
        CustomState::None | CustomState::Off => Ok("already_off"),
        CustomState::Custom => {
            fs::rename(cf, cf_off).map_err(|e| {
                KilnError::general(format!(
                    "Cannot rename {} to {}: {e}",
                    cf.display(),
                    cf_off.display()
                ))
            })?;
            if let Some(p) = cf.parent() {
                sync_dir(p);
            }
            Ok("disabled")
        }
    }
}

pub fn enable_custom(cf: &Path, cf_off: &Path) -> Result<&'static str> {
    match mode_status(cf, cf_off)? {
        CustomState::Custom => Ok("already_on"),
        CustomState::None => Err(KilnError::invalid(format!(
            "No saved recipe at {}.",
            cf_off.display()
        ))),
        CustomState::Off => {
            fs::rename(cf_off, cf).map_err(|e| {
                KilnError::general(format!(
                    "Cannot rename {} to {}: {e}",
                    cf_off.display(),
                    cf.display()
                ))
            })?;
            if let Some(p) = cf.parent() {
                sync_dir(p);
            }
            Ok("enabled")
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn custom_lifecycle_conflict_and_ambiguous_pair() {
        let tmp = TempDir::new().unwrap();
        let pkg = tmp.path().join("packages.json");
        let cf = tmp.path().join("Containerfile");
        let cf_off = tmp.path().join("Containerfile.off");

        let list = PackageList {
            version: 1,
            add: vec!["htop".to_string(), "ripgrep".to_string()],
            remove: vec!["papers".to_string()],
        };
        fs::write(&pkg, serde_json::to_vec(&list).unwrap()).unwrap();

        let created = create_exclusive(&pkg, &cf, &cf_off).unwrap();
        assert_eq!(created.state, "created");
        let created_bytes = fs::read(&cf).unwrap();
        let created_text = String::from_utf8(created_bytes.clone()).unwrap();
        for step in render_dnf_steps(&list) {
            assert!(created_text.contains(&step), "missing step: {step}");
        }

        // Exclusive create refuses overwriting existing Containerfile.
        assert_eq!(create_exclusive(&pkg, &cf, &cf_off).unwrap_err().exit_code(), 4);
        assert_eq!(fs::read(&cf).unwrap(), created_bytes);

        // Conflict check preserves concurrent edit.
        let old_sha = file_digest_or_absent(&cf).unwrap();
        let concurrent = format!("{created_text}\n# concurrent\n");
        fs::write(&cf, &concurrent).unwrap();
        assert_eq!(
            commit_content(b"FROM scratch\n", &old_sha, &cf, &cf_off)
                .unwrap_err()
                .exit_code(),
            4
        );
        assert!(fs::read_to_string(&cf).unwrap().contains("# concurrent"));

        // Matching digest commits atomically.
        let cur_sha = file_digest_or_absent(&cf).unwrap();
        let updated = format!("{created_text}\n# reviewed\n").into_bytes();
        commit_content(&updated, &cur_sha, &cf, &cf_off).unwrap();
        assert_eq!(fs::read(&cf).unwrap(), updated);

        // Disable preserves exact bytes; create refused while .off exists; enable restores identically.
        assert_eq!(disable_custom(&cf, &cf_off).unwrap(), "disabled");
        assert!(!cf.exists() && fs::read(&cf_off).unwrap() == updated);
        assert_eq!(create_exclusive(&pkg, &cf, &cf_off).unwrap_err().exit_code(), 4);
        assert_eq!(enable_custom(&cf, &cf_off).unwrap(), "enabled");
        assert_eq!(fs::read(&cf).unwrap(), updated);
        assert!(!cf_off.exists());

        // Ambiguous pair refused without mutating either file.
        fs::write(&cf_off, b"saved off\n").unwrap();
        assert_eq!(mode_status(&cf, &cf_off).unwrap_err().exit_code(), 2);
        assert_eq!(fs::read(&cf).unwrap(), updated);
        assert_eq!(fs::read(&cf_off).unwrap(), b"saved off\n");
    }
}
