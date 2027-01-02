use crate::error::{Result, TetherError};
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::Command;

const RFKILL_TYPE_BLUETOOTH: u8 = 2;
const RFKILL_OP_CHANGE: u8 = 2;
const RFKILL_OP_CHANGE_ALL: u8 = 3;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RfkillSwitch {
    pub index: u32,
    pub kind: String,
    pub name: String,
    pub soft: bool,
    pub hard: bool,
}

pub fn rfkill_root() -> PathBuf {
    std::env::var_os("REYNARD_RFKILL_SYSFS")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/sys/class/rfkill"))
}

pub fn list_switches(root: &Path) -> Vec<RfkillSwitch> {
    let mut out = Vec::new();
    let Ok(entries) = fs::read_dir(root) else {
        return out;
    };
    for ent in entries.flatten() {
        let fname = ent.file_name().to_string_lossy().into_owned();
        let Some(idx_s) = fname.strip_prefix("rfkill") else {
            continue;
        };
        let Ok(index) = idx_s.parse::<u32>() else {
            continue;
        };
        let dir = ent.path();
        let read_trim = |f: &str| {
            fs::read_to_string(dir.join(f))
                .map(|s| s.trim().to_string())
                .unwrap_or_default()
        };
        out.push(RfkillSwitch {
            index,
            kind: read_trim("type"),
            name: read_trim("name"),
            soft: read_trim("soft") == "1",
            hard: read_trim("hard") == "1",
        });
    }
    out.sort_by_key(|s| s.index);
    out
}

/// Returns the indices to soft-block when turning Bluetooth off.
/// Blocks only `hci*` switches when present so platform ACPI rfkill switches
/// are left untouched; otherwise returns empty to signal blocking all bluetooth switches.
pub fn bluetooth_block_targets(switches: &[RfkillSwitch]) -> Vec<u32> {
    let hci: Vec<u32> = switches
        .iter()
        .filter(|s| s.kind == "bluetooth" && s.name.starts_with("hci"))
        .map(|s| s.index)
        .collect();
    hci
}

fn encode_rfkill_event(idx: u32, rtype: u8, op: u8, soft: bool) -> [u8; 8] {
    let mut buf = [0u8; 8];
    buf[0..4].copy_from_slice(&idx.to_ne_bytes());
    buf[4] = rtype;
    buf[5] = op;
    buf[6] = u8::from(soft);
    buf[7] = 0;
    buf
}

fn write_rfkill_event(idx: u32, rtype: u8, op: u8, soft: bool) -> std::io::Result<()> {
    let mut dev = OpenOptions::new().write(true).open("/dev/rfkill")?;
    dev.write_all(&encode_rfkill_event(idx, rtype, op, soft))
}

/// Soft-blocks or unblocks Bluetooth via `/dev/rfkill`, falling back to `rfkill` CLI
/// if `/dev/rfkill` is not writable or needs polkit/helper handling.
pub fn set_bluetooth_blocked(blocked: bool) -> Result<()> {
    let switches = list_switches(&rfkill_root());
    let targets = if blocked {
        bluetooth_block_targets(&switches)
    } else {
        Vec::new()
    };

    if !targets.is_empty() {
        let mut all_ok = true;
        for &idx in &targets {
            if write_rfkill_event(idx, RFKILL_TYPE_BLUETOOTH, RFKILL_OP_CHANGE, blocked).is_err() {
                all_ok = false;
                break;
            }
        }
        if all_ok {
            return Ok(());
        }
        let mut cmd = Command::new("rfkill");
        cmd.arg(if blocked { "block" } else { "unblock" });
        for idx in targets {
            cmd.arg(idx.to_string());
        }
        let st = cmd
            .status()
            .map_err(|e| TetherError::runtime(format!("cannot run rfkill: {e}")))?;
        if !st.success() {
            return Err(TetherError::runtime("rfkill failed to update Bluetooth hci switches"));
        }
        return Ok(());
    }

    if write_rfkill_event(0, RFKILL_TYPE_BLUETOOTH, RFKILL_OP_CHANGE_ALL, blocked).is_ok() {
        return Ok(());
    }
    let st = Command::new("rfkill")
        .args([if blocked { "block" } else { "unblock" }, "bluetooth"])
        .status()
        .map_err(|e| TetherError::runtime(format!("cannot run rfkill: {e}")))?;
    if !st.success() {
        return Err(TetherError::runtime("rfkill failed to update Bluetooth radio"));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tempfile::TempDir;

    #[test]
    fn filters_only_hci_bluetooth_switches() {
        let switches = vec![
            RfkillSwitch {
                index: 1,
                kind: "wlan".into(),
                name: "phy0".into(),
                soft: false,
                hard: false,
            },
            RfkillSwitch {
                index: 4,
                kind: "bluetooth".into(),
                name: "tpacpi_bluetooth_sw".into(),
                soft: false,
                hard: false,
            },
            RfkillSwitch {
                index: 5,
                kind: "bluetooth".into(),
                name: "hci0".into(),
                soft: false,
                hard: false,
            },
            RfkillSwitch {
                index: 6,
                kind: "bluetooth".into(),
                name: "hci1".into(),
                soft: true,
                hard: false,
            },
        ];
        assert_eq!(bluetooth_block_targets(&switches), vec![5, 6]);
        let only_platform = vec![switches[1].clone()];
        assert!(bluetooth_block_targets(&only_platform).is_empty());
    }

    #[test]
    fn reads_sysfs_switches_and_encodes_event() {
        let tmp = TempDir::new().unwrap();
        let d = tmp.path().join("rfkill7");
        fs::create_dir_all(&d).unwrap();
        fs::write(d.join("type"), "bluetooth\n").unwrap();
        fs::write(d.join("name"), "hci0\n").unwrap();
        fs::write(d.join("soft"), "1\n").unwrap();
        fs::write(d.join("hard"), "0\n").unwrap();
        let list = list_switches(tmp.path());
        assert_eq!(list.len(), 1);
        assert_eq!(list[0].index, 7);
        assert!(list[0].soft && !list[0].hard);

        let ev = encode_rfkill_event(7, RFKILL_TYPE_BLUETOOTH, RFKILL_OP_CHANGE, true);
        assert_eq!(&ev[0..4], &7u32.to_ne_bytes());
        assert_eq!(&ev[4..8], &[2, 2, 1, 0]);
    }
}
