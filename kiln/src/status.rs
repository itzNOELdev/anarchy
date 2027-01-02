use crate::custom::{CustomState, effective_paths, mode_status};
use crate::dev_path::{current_uid, read_active_desktop_link};
use crate::fs_util::file_digest_or_absent;
use crate::identity::{current_identity, customization_fingerprint, effective_metadata_path, PackageList};
use crate::packages::{effective_packages_path, read_packages_list};
use crate::source::{effective_channel_path, read_channel, ChannelConfig};
use serde::Serialize;
use std::fs;
use std::path::PathBuf;
use std::process::Command;

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ImageStatus {
    pub version: u32,
    pub channel: String,
    pub booted_channel: String,
    pub pending_channel_switch: bool,
    pub edition: String,
    pub nvidia: bool,
    pub os_version: String,
    pub source_revision: String,
    pub source_fingerprint: String,
    pub dev_checkout: String,
    pub desktop_link: String,
    pub mode: String,
    pub packages: PackageList,
    pub booted_packages: PackageList,
    pub pending_packages: bool,
    pub pending_custom: bool,
    pub custom_path: String,
    pub custom_off_path: String,
    pub custom_off: bool,
    pub restart_pending: bool,
    pub last_error: String,
    pub last_error_time: String,
    pub error: String,
    pub local: bool,
}

pub fn collect_status() -> ImageStatus {
    let mut errors = Vec::new();
    let meta_path = effective_metadata_path();
    let cur = match current_identity(&meta_path, None) {
        Ok(c) => c,
        Err(e) => {
            errors.push(e.to_string());
            crate::identity::CurrentIdentity {
                source: "error".to_string(),
                local: false,
                edition: "unknown".to_string(),
                nvidia: false,
                channel: "stable".to_string(),
                upstream_repo: String::new(),
                release_digest: String::new(),
                base_digest: String::new(),
                source_revision: String::new(),
                source_fingerprint: String::new(),
                customization_mode: "plain".to_string(),
                customization_fingerprint: String::new(),
                packages: PackageList::default(),
                raw_ref: String::new(),
                docker_ref: String::new(),
            }
        }
    };

    let req_ch = match read_channel(&effective_channel_path()) {
        Ok(c) => c,
        Err(e) => {
            errors.push(e.to_string());
            ChannelConfig::stable()
        }
    };

    let pkgs = match read_packages_list(&effective_packages_path()) {
        Ok(p) => p,
        Err(e) => {
            errors.push(e.to_string());
            PackageList::default()
        }
    };

    let (cf_path, cf_off_path) = effective_paths();
    let (cf_state, ambiguous) = match mode_status(&cf_path, &cf_off_path) {
        Ok(s) => (s, false),
        Err(e) => {
            errors.push(e.to_string());
            (CustomState::None, true)
        }
    };

    let mode = if ambiguous {
        "ambiguous"
    } else if cf_state == CustomState::Custom {
        "custom"
    } else if !pkgs.add.is_empty() || !pkgs.remove.is_empty() {
        "list"
    } else if cf_state == CustomState::Off {
        "off"
    } else {
        "plain"
    };

    let desired_fp = customization_fingerprint(&pkgs);
    let (pending_packages, pending_custom) = if mode == "custom" {
        let cf_sha = file_digest_or_absent(&cf_path).unwrap_or_default();
        (false, cur.customization_mode != "custom" || cf_sha != cur.customization_fingerprint)
    } else if mode == "list" {
        (desired_fp != cur.customization_fingerprint, false)
    } else {
        (
            !cur.packages.add.is_empty()
                || !cur.packages.remove.is_empty()
                || cur.customization_mode == "custom",
            false,
        )
    };

    let restart_pending = Command::new("reynard-state")
        .arg("list")
        .output()
        .ok()
        .filter(|o| o.status.success())
        .map(|o| {
            String::from_utf8_lossy(&o.stdout)
                .lines()
                .any(|l| l == "reboot-required")
        })
        .unwrap_or(false);

    let mut os_version = String::new();
    if let Ok(text) = fs::read_to_string("/usr/lib/os-release") {
        for line in text.lines() {
            if let Some(v) = line.strip_prefix("IMAGE_VERSION=") {
                os_version = v.trim().trim_matches('"').to_string();
                break;
            }
            if let Some(v) = line.strip_prefix("VERSION_ID=") {
                os_version = v.trim().trim_matches('"').to_string();
            }
        }
    }

    let desktop_link = read_active_desktop_link(current_uid()).unwrap_or_default();

    let state_base = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state")));
    let mut last_error = String::new();
    let mut last_error_time = String::new();
    if let Some(base) = state_base
        && let Ok(text) = fs::read_to_string(base.join("reynard/image-last-error.json"))
        && let Ok(val) = serde_json::from_str::<serde_json::Value>(&text)
    {
        last_error = val
            .get("message")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
        last_error_time = val
            .get("time")
            .and_then(|v| v.as_str())
            .unwrap_or("")
            .to_string();
    }

    let pending_channel_switch = req_ch.channel != cur.channel;
    let dev_checkout = if req_ch.channel == "dev" {
        req_ch.checkout.unwrap_or_default()
    } else {
        String::new()
    };

    ImageStatus {
        version: 1,
        channel: req_ch.channel,
        booted_channel: cur.channel,
        pending_channel_switch,
        edition: cur.edition,
        nvidia: cur.nvidia,
        os_version,
        source_revision: cur.source_revision,
        source_fingerprint: cur.source_fingerprint,
        dev_checkout,
        desktop_link,
        mode: mode.to_string(),
        packages: pkgs,
        booted_packages: cur.packages,
        pending_packages,
        pending_custom,
        custom_path: cf_path.to_string_lossy().to_string(),
        custom_off_path: cf_off_path.to_string_lossy().to_string(),
        custom_off: cf_state == CustomState::Off,
        restart_pending,
        last_error,
        last_error_time,
        error: errors.join("; "),
        local: cur.local,
    }
}
