//! The computer as the helper finds it.

use crate::broker::{Outside, Peer};
use crate::pam;
use crate::wire::{Not, Use};
use anyhow::{Context, Result, bail};
use std::ffi::{CStr, CString};
use std::fs;
use std::io::Write;
use std::os::unix::net::UnixStream;
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::{SystemTime, UNIX_EPOCH};

pub struct System;

const SCANNER: &str = "/run/anarchy/mask-scan.sock";
/// Asks for the password and nothing else.
const PASSWORD: &str = "anarchy-mask-password";
/// Where new login lines are tried before they are put in place.
const TRIED: &str = "anarchy-mask-try";

/// The session a program was started in, from its control group.
fn session_of(cgroup: &str) -> Option<&str> {
    let name = cgroup.lines().next()?.split('/').find_map(|p| p.strip_prefix("session-")?.strip_suffix(".scope"))?;
    name.chars().all(|c| c.is_ascii_alphanumeric()).then_some(name)
}

/// Whether what `loginctl` says is of a session on this computer's own screen.
fn in_front(says: &str) -> bool {
    let is = |line: &str| says.lines().any(|l| l == line);
    is("Remote=no") && is("Active=yes") && says.lines().any(|l| l.strip_prefix("Seat=").is_some_and(|s| !s.is_empty()))
}

fn says(program: &str, args: &[&str], input: Option<&[u8]>) -> Result<Vec<u8>> {
    let mut child = Command::new(program)
        .args(args)
        .env_clear()
        .env("LC_ALL", "C")
        .stdin(if input.is_some() { Stdio::piped() } else { Stdio::null() })
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .with_context(|| format!("starting {program}"))?;
    // What goes in is far shorter than what a pipe holds back, or is read whole
    // before anything comes out.
    if let Some(input) = input {
        child.stdin.take().context("no way in")?.write_all(input)?;
    }
    let out = child.wait_with_output()?;
    if !out.status.success() {
        bail!("{program}: {}", String::from_utf8_lossy(&out.stderr).trim());
    }
    Ok(out.stdout)
}

fn lid_closed(dir: &Path) -> bool {
    fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .any(|lid| fs::read_to_string(lid.path().join("state")).is_ok_and(|s| s.contains("closed")))
}

fn entry(
    find: impl Fn(&mut libc::passwd, &mut [libc::c_char], &mut *mut libc::passwd) -> i32,
) -> Option<(u32, String)> {
    let mut buffer = vec![0; 16 * 1024];
    // SAFETY: a passwd of zeros is valid, and is filled in or not used.
    let mut found: libc::passwd = unsafe { std::mem::zeroed() };
    let mut at = std::ptr::null_mut();
    if find(&mut found, &mut buffer, &mut at) != 0 || at.is_null() {
        return None;
    }
    // SAFETY: the name points into `buffer`, which is still here.
    let name = unsafe { CStr::from_ptr(found.pw_name) }.to_str().ok()?.to_string();
    Some((found.pw_uid, name))
}

impl Outside for System {
    fn now(&self) -> u64 {
        SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs())
    }

    fn uid(&self, user: &str) -> Option<u32> {
        let name = CString::new(user).ok()?;
        // SAFETY: every pointer is to something that outlives the call.
        entry(|p, b, at| unsafe { libc::getpwnam_r(name.as_ptr(), p, b.as_mut_ptr(), b.len(), at) }).map(|e| e.0)
    }

    fn user(&self, uid: u32) -> Option<String> {
        // SAFETY: as above.
        entry(|p, b, at| unsafe { libc::getpwuid_r(uid, p, b.as_mut_ptr(), b.len(), at) }).map(|e| e.1)
    }

    fn password(&self, user: &str, password: &str) -> bool {
        pam::opens(PASSWORD, user, password)
    }

    fn here(&self, uid: u32, peer: Peer, r#for: Use) -> Result<(), Not> {
        if lid_closed(Path::new("/proc/acpi/button/lid")) {
            return Err(Not::LidClosed);
        }
        // Nobody is logged in yet, and only greetd, on this very screen, asks.
        if r#for == Use::Login {
            return Ok(());
        }
        let group = fs::read_to_string(format!("/proc/{}/cgroup", peer.pid)).map_err(|_| Not::NotHere)?;
        // What the desktop starts belongs to no session, so there it is the
        // user's own on the screen.
        let session = match session_of(&group) {
            Some(session) => session.to_string(),
            None => {
                let shown = says("loginctl", &["show-user", &uid.to_string(), "-p", "Display", "--value"], None)
                    .map_err(|_| Not::NotHere)?;
                String::from_utf8_lossy(&shown).trim().to_string()
            }
        };
        if session.is_empty() {
            return Err(Not::NotHere);
        }
        let told = says("loginctl", &["show-session", &session, "-p", "Remote", "-p", "Active", "-p", "Seat"], None)
            .map_err(|_| Not::NotHere)?;
        if in_front(&String::from_utf8_lossy(&told)) { Ok(()) } else { Err(Not::NotHere) }
    }

    fn scanner(&self) -> Result<UnixStream> {
        UnixStream::connect(SCANNER).context("the scanner isn't there")
    }

    fn seal(&self, uid: u32, plain: &[u8]) -> Result<(Vec<u8>, bool)> {
        let chip = Path::new("/sys/class/tpm/tpm0").exists();
        // Not bound to what was started, or every update would forget the faces.
        let args = [
            &format!("--name=anarchy-mask-{uid}"),
            "--with-key=auto",
            "--tpm2-pcrs=",
            "--tpm2-public-key=",
            "encrypt",
            "-",
            "-",
        ];
        let args: Vec<&str> = args.iter().map(|a| a.as_ref()).collect();
        Ok((says("systemd-creds", &args, Some(plain)).context("sealing the faces")?, chip))
    }

    fn unseal(&self, uid: u32, sealed: &[u8]) -> Result<Vec<u8>> {
        says("systemd-creds", &[&format!("--name=anarchy-mask-{uid}"), "decrypt", "-", "-"], Some(sealed))
            .context("opening the faces")
    }

    fn opens(&self, lines: &str, user: &str, password: &str) -> bool {
        let file = Path::new("/etc/pam.d").join(TRIED);
        if let Err(e) = fs::write(&file, lines) {
            eprintln!("mask: the new login lines can't be tried: {e}");
            return false;
        }
        let opens = pam::opens(TRIED, user, password);
        let _ = fs::remove_file(&file);
        opens
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_session_is_told_from_the_desktops_own() {
        assert_eq!(session_of("0::/user.slice/user-1000.slice/session-12.scope\n"), Some("12"));
        assert_eq!(session_of("0::/user.slice/user-1000.slice/session-c1.scope/x\n"), Some("c1"));
        assert_eq!(session_of("0::/user.slice/user-1000.slice/user@1000.service/app.slice/app-foot.scope\n"), None);
        assert_eq!(session_of("0::/system.slice/session-$(x).scope\n"), None);
        assert_eq!(session_of(""), None);
    }

    #[test]
    fn only_the_screen_in_front_counts() {
        assert!(in_front("Remote=no\nActive=yes\nSeat=seat0\n"));
        for not in [
            "Remote=yes\nActive=yes\nSeat=\n",
            "Remote=no\nActive=no\nSeat=seat0\n",
            "Remote=no\nActive=yes\nSeat=\n",
            "",
        ] {
            assert!(!in_front(not), "{not:?}");
        }
    }

    #[test]
    fn a_closed_lid_is_seen() {
        let dir = tempfile::tempdir().unwrap();
        assert!(!lid_closed(dir.path()));
        fs::create_dir(dir.path().join("LID0")).unwrap();
        fs::write(dir.path().join("LID0/state"), "state:      open\n").unwrap();
        assert!(!lid_closed(dir.path()));
        fs::write(dir.path().join("LID0/state"), "state:      closed\n").unwrap();
        assert!(lid_closed(dir.path()));
    }

    #[test]
    fn users_are_found_both_ways() {
        assert_eq!(System.uid("root"), Some(0));
        assert_eq!(System.user(0).as_deref(), Some("root"));
        assert_eq!(System.uid("nobody-of-that-name"), None);
        assert_eq!(System.uid("a\0b"), None);
    }
}
