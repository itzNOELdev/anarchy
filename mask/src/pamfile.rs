//! The lines that ask for a face in `/etc/pam.d`. Only these are ever added or
//! taken out; the password's own are not touched, and nothing is put in place
//! before the password was seen to open with it.

use crate::wire::Use;
use anyhow::{Context, Result, bail};
use std::fs;
use std::io::{ErrorKind, Write};
use std::os::unix::fs::{MetadataExt, PermissionsExt};
use std::path::PathBuf;

const MARK: &str = "pam_mask.so";
/// A face is enough. Anything else, a typed password too, goes on as if the
/// line weren't there.
const AUTH: &str = "auth       [success=done default=ignore] pam_mask.so";
/// Notices that the password was used, and never decides.
const ACCOUNT: &str = "account    optional     pam_mask.so";

pub struct Dirs {
    /// `/etc/pam.d`, and where the system's own files are when there is none in it.
    pub etc: PathBuf,
    pub vendor: PathBuf,
}

fn file(r#for: Use) -> &'static str {
    match r#for {
        Use::Prompt => "polkit-1",
        Use::Login => "greetd",
        _ => "sudo",
    }
}

fn with(lines: &str) -> Result<String> {
    let clean = without(lines);
    let mut out = Vec::new();
    let (mut auth, mut account) = (false, false);
    // A finger or a security key keeps its place: after ours, its line would
    // still wait for a touch when the password was already typed.
    let touch = |line: &str| line.contains("pam_fprintd.so") || line.contains("pam_u2f.so");
    let after = clean
        .lines()
        .enumerate()
        .filter(|(_, l)| !l.starts_with('#') && touch(l))
        .map(|(at, _)| at + 1)
        .last()
        .unwrap_or(0);
    for (at, line) in clean.lines().enumerate() {
        let kind = line.trim_start_matches('-').split_whitespace().next().unwrap_or("");
        if kind == "auth" && !auth && at >= after {
            out.push(AUTH);
            auth = true;
        }
        if kind == "account" && !account {
            out.push(ACCOUNT);
            account = true;
        }
        out.push(line);
    }
    if !auth || !account {
        bail!("a login file without its password's lines");
    }
    Ok(out.join("\n") + "\n")
}

fn without(lines: &str) -> String {
    lines
        .lines()
        .filter(|l| l.trim_start().starts_with('#') || !l.contains(MARK))
        .fold(String::new(), |all, l| all + l + "\n")
}

impl Dirs {
    /// `opens` tries the password on the new lines.
    pub fn add(&self, r#for: Use, opens: &dyn Fn(&str) -> bool) -> Result<()> {
        let name = file(r#for);
        let now = match fs::read_to_string(self.etc.join(name)) {
            Err(e) if e.kind() == ErrorKind::NotFound => fs::read_to_string(self.vendor.join(name)),
            now => now,
        }
        .with_context(|| format!("no login file {name}"))?;
        let new = with(&now)?;
        if new == now {
            return Ok(());
        }
        if !opens(&new) {
            bail!("the password doesn't open with the new {name}, so it stays as it was");
        }
        self.put(name, &new)
    }

    pub fn remove(&self, r#for: Use) -> Result<()> {
        let name = file(r#for);
        let now = match fs::read_to_string(self.etc.join(name)) {
            Err(e) if e.kind() == ErrorKind::NotFound => return Ok(()),
            now => now?,
        };
        let old = without(&now);
        if old == now {
            return Ok(());
        }
        // One that was only there for our line goes with it.
        if fs::read_to_string(self.vendor.join(name)).is_ok_and(|vendor| without(&vendor) == old) {
            return Ok(fs::remove_file(self.etc.join(name))?);
        }
        self.put(name, &old)
    }

    fn put(&self, name: &str, lines: &str) -> Result<()> {
        let (at, new) = (self.etc.join(name), self.etc.join(format!(".{name}.anarchy")));
        let mode = fs::metadata(&at).map_or(0o644, |m| m.mode() & 0o777);
        let _ = fs::remove_file(&new);
        let mut to = fs::OpenOptions::new().write(true).create_new(true).open(&new)?;
        // Not left to the umask, which is strict here: programs that aren't
        // root read these too.
        to.set_permissions(fs::Permissions::from_mode(mode))?;
        to.write_all(lines.as_bytes())?;
        to.sync_all()?;
        Ok(fs::rename(&new, &at)?)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SUDO: &str = "#%PAM-1.0\nauth       include      system-auth\naccount    include      system-auth\nsession    include      system-auth\n";

    fn dirs() -> (tempfile::TempDir, Dirs) {
        let dir = tempfile::tempdir().unwrap();
        let dirs = Dirs { etc: dir.path().join("etc"), vendor: dir.path().join("usr") };
        fs::create_dir(&dirs.etc).unwrap();
        fs::create_dir(&dirs.vendor).unwrap();
        fs::write(dirs.etc.join("sudo"), SUDO).unwrap();
        fs::write(dirs.vendor.join("polkit-1"), SUDO).unwrap();
        (dir, dirs)
    }

    #[test]
    fn the_face_goes_before_the_password_and_comes_out_without_a_trace() {
        let (_dir, dirs) = dirs();
        let read = |name: &str| fs::read_to_string(dirs.etc.join(name));
        fs::set_permissions(dirs.etc.join("sudo"), fs::Permissions::from_mode(0o666)).unwrap();
        dirs.add(Use::Sudo, &|_| true).unwrap();
        assert_eq!(fs::metadata(dirs.etc.join("sudo")).unwrap().mode() & 0o777, 0o666, "whatever the umask");
        let lines = read("sudo").unwrap();
        assert_eq!(lines.lines().nth(1).unwrap(), AUTH);
        assert!(lines.contains("auth       include      system-auth"));
        // Behind a finger, whichever of them came first.
        let finger = format!("auth sufficient pam_fprintd.so\n{lines}");
        assert_eq!(with(&finger).unwrap(), finger);
        let gate = "auth [success=1 default=ignore] pam_exec.so quiet lid\nauth sufficient pam_fprintd.so\n";
        assert_eq!(with(&format!("{gate}{SUDO}")).unwrap().lines().nth(3).unwrap(), AUTH);
        // Twice is once.
        dirs.add(Use::Sudo, &|_| panic!("nothing new to try")).unwrap();
        assert_eq!(read("sudo").unwrap(), lines);
        dirs.remove(Use::Sudo).unwrap();
        assert_eq!(read("sudo").unwrap(), SUDO);
    }

    #[test]
    fn what_doesnt_open_is_not_put_in_place() {
        let (_dir, dirs) = dirs();
        assert!(dirs.add(Use::Sudo, &|_| false).is_err());
        assert_eq!(fs::read_to_string(dirs.etc.join("sudo")).unwrap(), SUDO);
        assert_eq!(fs::read_dir(&dirs.etc).unwrap().count(), 1);
        assert!(dirs.add(Use::Login, &|_| true).is_err(), "there is no greetd file here");
        fs::write(dirs.etc.join("sudo"), "account required pam_unix.so\n").unwrap();
        assert!(dirs.add(Use::Sudo, &|_| true).is_err());
    }

    #[test]
    fn a_file_of_the_systems_is_copied_and_the_copy_goes_again() {
        let (_dir, dirs) = dirs();
        dirs.add(Use::Prompt, &|_| true).unwrap();
        assert!(fs::read_to_string(dirs.etc.join("polkit-1")).unwrap().contains(MARK));
        dirs.remove(Use::Prompt).unwrap();
        assert!(!dirs.etc.join("polkit-1").exists());
        assert_eq!(fs::read_to_string(dirs.vendor.join("polkit-1")).unwrap(), SUDO);
    }

    #[test]
    fn other_changes_to_the_file_stay() {
        let (_dir, dirs) = dirs();
        let finger = format!("auth      sufficient pam_fprintd.so\n{SUDO}");
        dirs.add(Use::Sudo, &|_| true).unwrap();
        let now = fs::read_to_string(dirs.etc.join("sudo")).unwrap();
        fs::write(dirs.etc.join("sudo"), format!("auth      sufficient pam_fprintd.so\n{now}")).unwrap();
        dirs.remove(Use::Sudo).unwrap();
        assert_eq!(fs::read_to_string(dirs.etc.join("sudo")).unwrap(), finger);
    }
}
