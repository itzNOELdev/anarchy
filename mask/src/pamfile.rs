//! The lines that ask for a face, in the files the login files include
//! (`reynard-sudo` in `/etc/pam.d` and so on). Only these are ever added or
//! taken out; the login files themselves are not touched, and nothing is put in
//! place before the password was seen to open with it.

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

/// The login file, and the one of ours that it includes.
fn files(r#for: Use) -> (&'static str, &'static str) {
    match r#for {
        Use::Prompt => ("polkit-1", "reynard-polkit"),
        Use::Login => ("greetd", "reynard-login"),
        _ => ("sudo", "reynard-sudo"),
    }
}

fn kind(line: &str) -> &str {
    line.trim_start_matches('-').split_whitespace().next().unwrap_or("")
}

fn with(lines: &str) -> String {
    let clean = without(lines);
    let mut out: Vec<&str> = clean.lines().collect();
    // A finger or a security key keeps its place: after ours, its line would
    // still wait for a touch when the password was already typed.
    let touch = |l: &&str| !l.starts_with('#') && (l.contains("pam_fprintd.so") || l.contains("pam_u2f.so"));
    let after = out.iter().rposition(touch).map(|at| at + 1);
    let first = |out: &[&str], what: &str| out.iter().position(|l| kind(l) == what).unwrap_or(out.len());
    out.insert(after.unwrap_or_else(|| first(&out, "auth")), AUTH);
    out.insert(first(&out, "account"), ACCOUNT);
    out.join("\n") + "\n"
}

/// The login file as PAM reads it with these lines in ours, or nothing when it
/// doesn't include ours.
fn whole(login: &str, ours: &str, lines: &str) -> Option<String> {
    let mut read = [false; 2];
    let mut out = String::new();
    for line in login.lines() {
        let words: Vec<&str> = line.split_whitespace().collect();
        if let [what @ ("auth" | "account"), "include", from] = words[..]
            && from == ours
        {
            read[usize::from(what == "account")] = true;
            lines.lines().filter(|l| kind(l) == what).for_each(|l| out += &format!("{l}\n"));
        } else {
            out += &format!("{line}\n");
        }
    }
    (read == [true; 2]).then_some(out)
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
        let (login, ours) = files(r#for);
        let now = self.ours(ours)?;
        let new = with(&now);
        if new == now {
            return Ok(());
        }
        let file = match fs::read_to_string(self.etc.join(login)) {
            Err(e) if e.kind() == ErrorKind::NotFound => fs::read_to_string(self.vendor.join(login)),
            file => file,
        }
        .with_context(|| format!("no login file {login}"))?;
        let Some(all) = whole(&file, ours, &new) else {
            bail!("the login file {login} was changed and doesn't include {ours}");
        };
        if !opens(&all) {
            bail!("the password doesn't open with the new {ours}, so it stays as it was");
        }
        self.put(ours, &new)
    }

    pub fn remove(&self, r#for: Use) -> Result<()> {
        let (_, ours) = files(r#for);
        let now = self.ours(ours)?;
        let old = without(&now);
        if old == now {
            return Ok(());
        }
        // With nothing left in it, the system's own empty one is read again.
        if old.lines().all(|l| l.trim().is_empty() || l.starts_with('#')) {
            return Ok(fs::remove_file(self.etc.join(ours))?);
        }
        self.put(ours, &old)
    }

    fn ours(&self, name: &str) -> Result<String> {
        match fs::read_to_string(self.etc.join(name)) {
            Err(e) if e.kind() == ErrorKind::NotFound => Ok(String::new()),
            now => Ok(now?),
        }
    }

    fn put(&self, name: &str, lines: &str) -> Result<()> {
        let (at, new) = (self.etc.join(name), self.etc.join(format!(".{name}.reynard")));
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

    const LOGIN: &str = "#%PAM-1.0\nauth       include      ours\nauth       include      system-auth\naccount    include      ours\naccount    include      system-auth\nsession    include      system-auth\n";
    const FINGER: &str = "auth [success=1 default=ignore] pam_exec.so quiet lid\nauth sufficient pam_fprintd.so\n";

    fn dirs() -> (tempfile::TempDir, Dirs) {
        let dir = tempfile::tempdir().unwrap();
        let dirs = Dirs { etc: dir.path().join("etc"), vendor: dir.path().join("usr") };
        fs::create_dir(&dirs.etc).unwrap();
        fs::create_dir(&dirs.vendor).unwrap();
        fs::write(dirs.etc.join("sudo"), LOGIN.replace("ours", "reynard-sudo")).unwrap();
        fs::write(dirs.vendor.join("polkit-1"), LOGIN.replace("ours", "reynard-polkit")).unwrap();
        (dir, dirs)
    }

    #[test]
    fn the_face_goes_before_the_password_and_comes_out_without_a_trace() {
        let (_dir, dirs) = dirs();
        for (r#for, name) in [(Use::Sudo, "reynard-sudo"), (Use::Prompt, "reynard-polkit")] {
            let tried = std::cell::RefCell::new(String::new());
            dirs.add(r#for, &|lines| {
                *tried.borrow_mut() = lines.into();
                true
            })
            .unwrap();
            let now = fs::read_to_string(dirs.etc.join(name)).unwrap();
            assert_eq!(now, format!("{AUTH}\n{ACCOUNT}\n"));
            assert_eq!(fs::metadata(dirs.etc.join(name)).unwrap().mode() & 0o777, 0o644, "whatever the umask");
            // Tried as PAM will read it.
            let whole = tried.into_inner();
            let lines: Vec<&str> = whole.lines().collect();
            assert_eq!(
                lines[1..5],
                [AUTH, "auth       include      system-auth", ACCOUNT, "account    include      system-auth"]
            );
            // Twice is once.
            dirs.add(r#for, &|_| panic!("nothing new to try")).unwrap();
            dirs.remove(r#for).unwrap();
            dirs.remove(r#for).unwrap();
        }
        assert_eq!(fs::read_dir(&dirs.etc).unwrap().count(), 1);
        assert_eq!(fs::read_to_string(dirs.etc.join("sudo")).unwrap(), LOGIN.replace("ours", "reynard-sudo"));
    }

    #[test]
    fn a_finger_stays_in_front_whichever_came_first() {
        let (_dir, dirs) = dirs();
        let at = dirs.etc.join("reynard-sudo");
        fs::write(&at, FINGER).unwrap();
        dirs.add(Use::Sudo, &|_| true).unwrap();
        let both = format!("{FINGER}{AUTH}\n{ACCOUNT}\n");
        assert_eq!(fs::read_to_string(&at).unwrap(), both);
        assert_eq!(with(&both), both);
        dirs.remove(Use::Sudo).unwrap();
        assert_eq!(fs::read_to_string(&at).unwrap(), FINGER);
    }

    #[test]
    fn what_doesnt_open_is_not_put_in_place() {
        let (_dir, dirs) = dirs();
        assert!(dirs.add(Use::Sudo, &|_| false).is_err());
        assert!(dirs.add(Use::Login, &|_| true).is_err(), "there is no greetd file here");
        // Somebody's own, in which ours would do nothing.
        fs::write(dirs.etc.join("sudo"), "auth include system-auth\naccount include system-auth\n").unwrap();
        assert!(dirs.add(Use::Sudo, &|_| true).is_err());
        assert_eq!(fs::read_dir(&dirs.etc).unwrap().count(), 1);
    }
}
