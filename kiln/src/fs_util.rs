use crate::error::{KilnError, Result};
use rustix::fs::{Mode, OFlags, fchmod, fchown, fsync, openat, CWD};
use rustix::process::{Gid, Uid, geteuid};
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
use std::path::Path;
use tempfile::NamedTempFile;

pub fn has_control_chars(text: &str) -> bool {
    text.chars().any(|c| (c as u32) < 0x20 || (c as u32) == 0x7f)
}

pub fn sha256_bytes(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    hex::encode(hasher.finalize())
}

pub fn sha256_file(path: &Path) -> Result<String> {
    let mut file = open_regular_nofollow(path)?;
    let mut hasher = Sha256::new();
    let mut buf = [0u8; 65_536];
    loop {
        let n = file
            .read(&mut buf)
            .map_err(|e| KilnError::general(format!("Cannot read {}: {e}", path.display())))?;
        if n == 0 {
            break;
        }
        hasher.update(&buf[..n]);
    }
    Ok(hex::encode(hasher.finalize()))
}

pub fn file_digest_or_absent(path: &Path) -> Result<String> {
    match fs::symlink_metadata(path) {
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok("absent".to_string()),
        Err(e) => Err(KilnError::general(format!(
            "Cannot inspect {}: {e}",
            path.display()
        ))),
        Ok(_) => sha256_file(path),
    }
}

/// Open a regular file without following symlinks (prevents lstat->open TOCTOU).
pub fn open_regular_nofollow(path: &Path) -> Result<File> {
    let fd = openat(
        CWD,
        path,
        OFlags::RDONLY | OFlags::NOFOLLOW | OFlags::CLOEXEC,
        Mode::empty(),
    )
    .map_err(|e| {
        if e == rustix::io::Errno::LOOP {
            KilnError::corrupt(format!("Refusing symlinked file: {}", path.display()))
        } else {
            KilnError::general(format!("Cannot open {}: {e}", path.display()))
        }
    })?;
    let file = File::from(fd);
    let meta = file
        .metadata()
        .map_err(|e| KilnError::general(format!("Cannot stat {}: {e}", path.display())))?;
    if !meta.file_type().is_file() {
        return Err(KilnError::corrupt(format!(
            "{} is not a regular file.",
            path.display()
        )));
    }
    Ok(file)
}

pub fn read_regular_string(path: &Path) -> Result<String> {
    let mut file = open_regular_nofollow(path)?;
    let mut s = String::new();
    file.read_to_string(&mut s).map_err(|e| {
        KilnError::corrupt(format!("Cannot read UTF-8 from {}: {e}", path.display()))
    })?;
    Ok(s)
}

pub fn read_regular_bytes(path: &Path) -> Result<Vec<u8>> {
    let mut file = open_regular_nofollow(path)?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)
        .map_err(|e| KilnError::general(format!("Cannot read {}: {e}", path.display())))?;
    Ok(buf)
}

pub fn is_symlink_or_non_dir(path: &Path) -> bool {
    match fs::symlink_metadata(path) {
        Ok(m) => m.file_type().is_symlink() || !m.file_type().is_dir(),
        Err(_) => false,
    }
}

pub fn ensure_dir(path: &Path, mode: u32, root_only: bool) -> Result<()> {
    if is_symlink_or_non_dir(path) {
        return Err(KilnError::general(format!(
            "Refusing unsafe directory path: {}",
            path.display()
        )));
    }
    if !path.exists() {
        fs::create_dir_all(path)
            .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", path.display())))?;
    }
    let meta = fs::symlink_metadata(path)
        .map_err(|e| KilnError::general(format!("Cannot stat {}: {e}", path.display())))?;
    if meta.file_type().is_symlink() || !meta.file_type().is_dir() {
        return Err(KilnError::general(format!(
            "Refusing non-directory at {}",
            path.display()
        )));
    }
    if root_only && geteuid().is_root() {
        let f = File::open(path)
            .map_err(|e| KilnError::general(format!("Cannot open {}: {e}", path.display())))?;
        let _ = fchown(&f, Some(Uid::ROOT), Some(Gid::ROOT));
        fchmod(&f, Mode::from_raw_mode(mode))
            .map_err(|e| KilnError::general(format!("Cannot chmod {}: {e}", path.display())))?;
    } else if root_only {
        fs::set_permissions(path, fs::Permissions::from_mode(mode))
            .map_err(|e| KilnError::general(format!("Cannot chmod {}: {e}", path.display())))?;
    }
    Ok(())
}

pub fn sync_dir(dir: &Path) {
    if let Ok(d) = File::open(dir) {
        let _ = fsync(&d);
    }
}

/// Atomically write bytes into `path` (temp file in same dir -> fsync -> chown/chmod -> rename -> dir fsync).
pub fn atomic_write_bytes(path: &Path, bytes: &[u8], mode: u32) -> Result<()> {
    if let Ok(meta) = fs::symlink_metadata(path) {
        if meta.file_type().is_symlink() || !meta.file_type().is_file() {
            return Err(KilnError::corrupt(format!(
                "Refusing non-regular target file: {}",
                path.display()
            )));
        }
    }
    let parent = path
        .parent()
        .ok_or_else(|| KilnError::invalid(format!("Path has no parent: {}", path.display())))?;
    if !parent.exists() {
        fs::create_dir_all(parent)
            .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", parent.display())))?;
    }
    let mut tmp = NamedTempFile::new_in(parent).map_err(|e| {
        KilnError::general(format!("Cannot create temp file in {}: {e}", parent.display()))
    })?;
    tmp.write_all(bytes)
        .map_err(|e| KilnError::general(format!("Cannot write temp file: {e}")))?;
    tmp.as_file()
        .sync_all()
        .map_err(|e| KilnError::general(format!("Cannot fsync temp file: {e}")))?;
    if geteuid().is_root() {
        fchown(tmp.as_file(), Some(Uid::ROOT), Some(Gid::ROOT)).map_err(|e| {
            KilnError::general(format!("Cannot chown {}: {e}", path.display()))
        })?;
    }
    fchmod(tmp.as_file(), Mode::from_raw_mode(mode))
        .map_err(|e| KilnError::general(format!("Cannot chmod {}: {e}", path.display())))?;
    tmp.persist(path).map_err(|e| {
        KilnError::general(format!("Cannot rename temp file to {}: {}", path.display(), e.error))
    })?;
    sync_dir(parent);
    Ok(())
}

pub fn atomic_write_json<T: Serialize>(path: &Path, value: &T, mode: u32) -> Result<()> {
    let mut buf = serde_json::to_vec_pretty(value)
        .map_err(|e| KilnError::general(format!("Cannot serialize JSON: {e}")))?;
    buf.push(b'\n');
    atomic_write_bytes(path, &buf, mode)
}

/// Exclusively create a new regular file (O_CREAT | O_EXCL). Never overwrites existing files.
pub fn write_exclusive_bytes(path: &Path, bytes: &[u8], mode: u32) -> Result<()> {
    let parent = path
        .parent()
        .ok_or_else(|| KilnError::invalid(format!("Path has no parent: {}", path.display())))?;
    if !parent.exists() {
        fs::create_dir_all(parent)
            .map_err(|e| KilnError::general(format!("Cannot create {}: {e}", parent.display())))?;
    }
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(mode)
        .open(path)
        .map_err(|e| {
            if e.kind() == std::io::ErrorKind::AlreadyExists {
                KilnError::conflict(format!(
                    "{} already exists; refusing to overwrite it.",
                    path.display()
                ))
            } else {
                KilnError::general(format!("Cannot create {}: {e}", path.display()))
            }
        })?;
    if let Err(e) = file.write_all(bytes).and_then(|()| file.sync_all()) {
        let _ = fs::remove_file(path);
        return Err(KilnError::general(format!(
            "Cannot write {}: {e}",
            path.display()
        )));
    }
    if geteuid().is_root() {
        let _ = fchown(&file, Some(Uid::ROOT), Some(Gid::ROOT));
    }
    let _ = fchmod(&file, Mode::from_raw_mode(mode));
    sync_dir(parent);
    Ok(())
}

pub fn file_mode(meta: &fs::Metadata) -> u32 {
    meta.mode() & 0o7777
}
