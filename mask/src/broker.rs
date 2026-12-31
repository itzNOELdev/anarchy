//! The helper that decides. It runs as root, once for each one who asks, keeps
//! the faces and the switches, and never opens a camera or a model: what the
//! camera sees comes from the scanner.

use crate::camera::Camera;
use crate::decide::{self, Look, Rules, Step, Stored};
use crate::enroll::{self, Enroll};
use crate::scan::hung_up;
use crate::seen::Seen;
use crate::wire::{self, Ask, Is, Not, Scan, Scanned, Tell, Use};
use crate::{pamfile, wire::write};
use anyhow::{Context, Result, anyhow};
use serde::{Deserialize, Serialize};
use std::fs::{self, File, OpenOptions, TryLockError};
use std::io::{BufReader, Write};
use std::os::unix::fs::OpenOptionsExt;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

const LOCKED_FOR: u64 = 5 * 60;
const PASSWORD_EVERY: u64 = 7 * 24 * 60 * 60;
const MOST_LOOKS: usize = 3;
/// The three that Poker Face makes available on a webcam.
const RISKY: [Use; 3] = [Use::Prompt, Use::Sudo, Use::Login];

/// Who asks, as the kernel says.
#[derive(Clone, Copy, Debug)]
pub struct Peer {
    pub uid: u32,
    pub pid: i32,
}

/// What the helper needs of the computer. Tests bring their own.
pub trait Outside {
    fn now(&self) -> u64;
    fn uid(&self, user: &str) -> Option<u32>;
    fn user(&self, uid: u32) -> Option<String>;
    fn password(&self, user: &str, password: &str) -> bool;
    /// Whether the one who asks sits in front of this computer.
    fn here(&self, uid: u32, peer: Peer, r#for: Use) -> Result<(), Not>;
    fn scanner(&self) -> Result<UnixStream>;
    /// The second is whether the security chip took part.
    fn seal(&self, uid: u32, plain: &[u8]) -> Result<(Vec<u8>, bool)>;
    fn unseal(&self, uid: u32, sealed: &[u8]) -> Result<Vec<u8>>;
    /// Whether the password still opens with these login lines.
    fn opens(&self, lines: &str, user: &str, password: &str) -> bool;
}

pub struct Place {
    /// Where the faces are kept.
    pub store: PathBuf,
    pub pam: pamfile::Dirs,
}

/// What isn't secret, but only root may change.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
struct State {
    looks: Vec<String>,
    camera: Option<Camera>,
    lock: bool,
    prompt: bool,
    sudo: bool,
    login: bool,
    poker: bool,
    chip: bool,
    strikes: u32,
    locked_until: u64,
    password_at: u64,
}

impl State {
    fn switch(&mut self, r#for: Use) -> &mut bool {
        match r#for {
            Use::Lock | Use::Try => &mut self.lock,
            Use::Prompt => &mut self.prompt,
            Use::Sudo => &mut self.sudo,
            Use::Login => &mut self.login,
        }
    }

    fn infrared(&self) -> bool {
        self.camera.as_ref().is_some_and(|c| c.infrared)
    }

    fn allowed(&self, r#for: Use) -> bool {
        let on = match r#for {
            Use::Try => true,
            Use::Lock => self.lock,
            Use::Prompt => self.prompt,
            Use::Sudo => self.sudo,
            Use::Login => self.login,
        };
        !self.looks.is_empty() && on && (!RISKY.contains(&r#for) || self.infrared() || self.poker)
    }

    fn locked_for(&self, now: u64) -> u64 {
        // A clock set back doesn't make it longer.
        self.locked_until.saturating_sub(now).min(LOCKED_FOR)
    }

    fn password_due(&self, now: u64) -> bool {
        // Nor does one set back make the password's time last.
        now.saturating_sub(self.password_at) > PASSWORD_EVERY || self.password_at > now + 24 * 60 * 60
    }

    fn strike(&mut self, now: u64) {
        self.strikes += 1;
        if self.strikes >= if self.infrared() { 5 } else { 3 } {
            (self.strikes, self.locked_until) = (0, now + LOCKED_FOR);
        }
    }

    fn password_used(&mut self, now: u64) {
        (self.strikes, self.locked_until, self.password_at) = (0, 0, now);
    }
}

/// A refusal on its way out through `?`.
#[derive(Debug)]
struct Said(Not);
impl std::fmt::Display for Said {
    fn fmt(&self, f: &mut std::fmt::Formatter) -> std::fmt::Result {
        write!(f, "{:?}", self.0)
    }
}
impl std::error::Error for Said {}

fn no<T>(why: Not) -> Result<T> {
    Err(Said(why).into())
}

pub struct Broker<'a> {
    pub place: &'a Place,
    pub outside: &'a dyn Outside,
}

impl Broker<'_> {
    /// Answers the one question a connection is for.
    pub fn serve(&self, mut to: UnixStream, peer: Peer) -> Result<()> {
        // Somebody who connects and says nothing doesn't stay.
        to.set_read_timeout(Some(Duration::from_secs(5)))?;
        to.set_write_timeout(Some(Duration::from_secs(5)))?;
        let ask = match wire::read(&mut BufReader::new(to.try_clone()?)) {
            Ok(Some(ask)) => ask,
            Ok(None) => return Ok(()),
            Err(_) => return write(&mut to, &Tell::Not { why: Not::Refused }),
        };
        let last = match self.answer(&mut to, peer, ask) {
            Ok(last) => last,
            Err(e) => Tell::Not {
                why: e.downcast_ref::<Said>().map(|s| s.0).unwrap_or_else(|| {
                    eprintln!("mask: {e:#}");
                    Not::Broken
                }),
            },
        };
        // Nobody may be left to hear it.
        let _ = write(&mut to, &last);
        Ok(())
    }

    fn answer(&self, to: &mut UnixStream, peer: Peer, ask: Ask) -> Result<Tell> {
        let own = peer.uid;
        match ask {
            Ask::State {} => self.is(own).map(|is| Tell::Is(Box::new(is))),
            Ask::Ready { r#for, user } => {
                let uid = self.whose(peer, r#for, user)?;
                self.may(uid, peer, r#for, &self.state(uid)?)?;
                Ok(Tell::Ready)
            }
            Ask::Look { r#for, user } => {
                let uid = self.whose(peer, r#for, user)?;
                self.look(to, uid, peer, r#for)
            }
            Ask::Learn { name, add, password } => self.learn(to, peer, &name, add, &password),
            Ask::Switch { r#for, on, password } => {
                let _held = self.hold(own)?;
                let mut state = self.state(own)?;
                if !on {
                    *state.switch(r#for) = false;
                    self.keep(own, &state)?;
                    self.sweep()?;
                    return Ok(Tell::Done);
                }
                if r#for == Use::Try {
                    return no(Not::Refused);
                }
                if state.looks.is_empty() {
                    return no(Not::Off);
                }
                let password = self.checked(own, password)?;
                state.password_used(self.outside.now());
                if RISKY.contains(&r#for) {
                    if !state.infrared() && !state.poker {
                        return no(Not::NeedsPoker);
                    }
                    let user = self.name(own)?;
                    self.place.pam.add(r#for, &|lines| self.outside.opens(lines, &user, &password))?;
                }
                *state.switch(r#for) = true;
                self.keep(own, &state)?;
                Ok(Tell::Done)
            }
            Ask::Poker { on, password } => {
                let _held = self.hold(own)?;
                let mut state = self.state(own)?;
                if on {
                    if state.looks.is_empty() {
                        return no(Not::Off);
                    }
                    if state.infrared() {
                        return no(Not::Refused);
                    }
                    self.checked(own, password)?;
                    state.password_used(self.outside.now());
                } else {
                    RISKY.iter().for_each(|r| *state.switch(*r) = false);
                }
                state.poker = on;
                self.keep(own, &state)?;
                self.sweep()?;
                Ok(Tell::Done)
            }
            Ask::Forget { name: None } => {
                let _held = self.hold(own)?;
                for file in [self.file(own, "faces"), self.file(own, "json")] {
                    match fs::remove_file(&file) {
                        Err(e) if e.kind() != std::io::ErrorKind::NotFound => return Err(e).context("forgetting"),
                        _ => {}
                    }
                }
                self.sweep()?;
                Ok(Tell::Done)
            }
            Ask::Forget { name: Some(name) } => {
                let _held = self.hold(own)?;
                let mut state = self.state(own)?;
                let mut looks = self.looks(own, &state)?;
                let had = looks.len();
                looks.retain(|l| l.name != name);
                if looks.len() == had {
                    return no(Not::Refused);
                }
                if looks.is_empty() {
                    drop(_held);
                    return self.answer(to, peer, Ask::Forget { name: None });
                }
                self.keep_looks(own, &mut state, &looks)?;
                Ok(Tell::Done)
            }
            Ask::Password { password } => {
                // Nothing to tell for one who has no face here, and no way to
                // try passwords that isn't there already.
                if self.state(own)?.looks.is_empty() {
                    return no(Not::Off);
                }
                self.checked(own, Some(password))?;
                self.password_used(own)
            }
            Ask::Used { user } => {
                if own != 0 {
                    return no(Not::Refused);
                }
                let uid = self.outside.uid(&user).ok_or(Said(Not::Off))?;
                self.password_used(uid)
            }
        }
    }

    fn password_used(&self, uid: u32) -> Result<Tell> {
        let _held = self.hold(uid)?;
        let mut state = self.state(uid)?;
        if state.looks.is_empty() {
            return no(Not::Off);
        }
        state.password_used(self.outside.now());
        self.keep(uid, &state)?;
        Ok(Tell::Done)
    }

    /// Whose face it is about. The user's own programs may ask for the lock
    /// screen and to try it; what makes root or logs in is asked by root alone.
    fn whose(&self, peer: Peer, r#for: Use, user: Option<String>) -> Result<u32> {
        match (user, RISKY.contains(&r#for)) {
            (None, false) => Ok(peer.uid),
            (Some(user), true) if peer.uid == 0 => self.outside.uid(&user).ok_or_else(|| Said(Not::Off).into()),
            _ => no(Not::Refused),
        }
    }

    fn may(&self, uid: u32, peer: Peer, r#for: Use, state: &State) -> Result<()> {
        let now = self.outside.now();
        if !state.allowed(r#for) {
            return no(Not::Off);
        }
        if state.locked_for(now) > 0 {
            return no(Not::LockedOut);
        }
        if state.password_due(now) {
            return no(Not::PasswordDue);
        }
        self.outside.here(uid, peer, r#for).map_err(|why| Said(why).into())
    }

    fn look(&self, to: &mut UnixStream, uid: u32, peer: Peer, r#for: Use) -> Result<Tell> {
        // Held to the end: tries can't be made side by side, each before the
        // other's strike is written down.
        let _held = self.hold(uid)?;
        let mut state = self.state(uid)?;
        self.may(uid, peer, r#for, &state)?;
        let camera = state.camera.clone().ok_or(Said(Not::Off))?;
        let mut scanner = self.start(&camera)?;
        write(to, &Tell::Looking { why: None })?;
        let looks = self.looks(uid, &state)?;
        let mut look = Look::new(Rules { alike: closeness(r#for, camera.infrared), infrared: camera.infrared }, &looks);
        let (mut said, began) = (None, Instant::now());
        let end = loop {
            let seen = match self.next(&mut scanner) {
                Ok(seen) => seen,
                Err(e) => {
                    if look.turned_away() {
                        state.strike(self.outside.now());
                        self.keep(uid, &state)?;
                    }
                    return Err(e);
                }
            };
            let gone = hung_up(to);
            let step = look.see(&seen);
            // The scanner tells the time of its frames; ours is what ends it.
            let slow = began.elapsed() > Duration::from_millis(decide::PATIENCE + 5000);
            match step {
                _ if gone || slow => {
                    if look.turned_away() {
                        state.strike(self.outside.now());
                        self.keep(uid, &state)?;
                    }
                    return no(if slow { Not::Broken } else { Not::Off });
                }
                Step::Look(why) if why != said => {
                    said = why;
                    // Should it fail, the next turn notices that they are gone.
                    let _ = write(to, &Tell::Looking { why });
                }
                Step::Look(_) => {}
                end => break end,
            }
        };
        match end {
            Step::Found => {
                state.strikes = 0;
                self.keep(uid, &state)?;
                Ok(Tell::Found)
            }
            Step::No { why, strike } => {
                if strike {
                    state.strike(self.outside.now());
                    self.keep(uid, &state)?;
                }
                Ok(Tell::Unknown { why })
            }
            Step::Look(_) => unreachable!(),
        }
    }

    fn learn(&self, to: &mut UnixStream, peer: Peer, name: &str, add: bool, password: &str) -> Result<Tell> {
        let uid = peer.uid;
        let fine = (1..=40).contains(&name.chars().count()) && !name.chars().any(char::is_control);
        if uid == 0 || !fine {
            return no(Not::Refused);
        }
        let _held = self.hold(uid)?;
        self.checked(uid, Some(password.into()))?;
        self.outside.here(uid, peer, Use::Try).map_err(Said)?;
        let mut state = self.state(uid)?;
        state.password_used(self.outside.now());
        let mut looks = if add { self.looks(uid, &state)? } else { Vec::new() };
        if add && (looks.is_empty() || looks.iter().any(|l| l.name == name)) {
            return no(Not::Refused);
        }
        if looks.len() >= MOST_LOOKS {
            return no(Not::TooMany);
        }
        let camera = match (add, &state.camera) {
            (true, Some(camera)) => camera.clone(),
            _ => self.cameras()?.into_iter().next().ok_or(Said(Not::CameraMissing))?,
        };
        let mut scanner = self.start(&camera)?;
        let mut enroll = Enroll::new(camera.infrared, &looks);
        let end = loop {
            let seen = self.next(&mut scanner)?;
            if hung_up(to) {
                return no(Not::Off);
            }
            match enroll.see(&seen) {
                enroll::Step::On { hint, turn } => {
                    let parts = enroll.parts.iter().map(|p| if *p { '1' } else { '0' }).collect();
                    write(to, &Tell::Learning { hint, turn, parts })?;
                }
                end => break end,
            }
        };
        if let enroll::Step::Failed(why) = end {
            return Ok(Tell::NotLearned { why });
        }
        let learned = enroll.stored(name);
        looks.push(learned);
        // Another camera is another risk: what was allowed for the old one isn't.
        let same = state.camera.as_ref().is_some_and(|c| c.id == camera.id && c.infrared == camera.infrared);
        if !same {
            state.poker = false;
            RISKY.iter().for_each(|r| *state.switch(*r) = false);
        }
        if state.looks.is_empty() {
            state.lock = true;
        }
        state.camera = Some(camera);
        self.keep_looks(uid, &mut state, &looks)?;
        self.sweep()?;
        Ok(Tell::Learned)
    }

    fn is(&self, uid: u32) -> Result<Is> {
        let (state, now) = (self.state(uid)?, self.outside.now());
        Ok(Is {
            lock: state.allowed(Use::Lock),
            prompt: state.allowed(Use::Prompt),
            sudo: state.allowed(Use::Sudo),
            login: state.allowed(Use::Login),
            poker: state.poker && !state.infrared(),
            chip: state.chip,
            locked_for: state.locked_for(now),
            password_due: !state.looks.is_empty() && state.password_due(now),
            best: self.cameras().unwrap_or_default().into_iter().next(),
            looks: state.looks,
            camera: state.camera,
        })
    }

    /// The password, once it is known to be right.
    fn checked(&self, uid: u32, password: Option<String>) -> Result<String> {
        let password = password.ok_or(Said(Not::WrongPassword))?;
        if password.is_empty() || password.contains('\0') || !self.outside.password(&self.name(uid)?, &password) {
            return no(Not::WrongPassword);
        }
        Ok(password)
    }

    fn name(&self, uid: u32) -> Result<String> {
        self.outside.user(uid).ok_or_else(|| Said(Not::Refused).into())
    }

    fn cameras(&self) -> Result<Vec<Camera>> {
        let mut scanner = self.outside.scanner()?;
        scanner.set_read_timeout(Some(Duration::from_secs(5)))?;
        write(&mut scanner, &Scan::List {})?;
        match wire::read(&mut BufReader::new(scanner))? {
            Some(Scanned::Cameras { cameras }) => Ok(cameras),
            _ => Err(anyhow!("the scanner doesn't say which cameras there are")),
        }
    }

    fn start(&self, camera: &Camera) -> Result<BufReader<UnixStream>> {
        let mut scanner = self.outside.scanner()?;
        scanner.set_read_timeout(Some(Duration::from_secs(8)))?;
        write(&mut scanner, &Scan::Look { camera: camera.id.clone() })?;
        Ok(BufReader::new(scanner))
    }

    fn next(&self, scanner: &mut BufReader<UnixStream>) -> Result<Seen> {
        match wire::read(scanner)? {
            Some(Scanned::Saw(seen)) => Ok(seen),
            Some(Scanned::Busy) => no(Not::CameraBusy),
            Some(Scanned::Missing) => no(Not::CameraMissing),
            _ => Err(anyhow!("the scanner stopped")),
        }
    }

    fn file(&self, uid: u32, kind: &str) -> PathBuf {
        self.place.store.join(format!("{uid}.{kind}"))
    }

    /// One at a time for each user. What waits, waits shortly: the lock screen
    /// lets go of a look at the first key typed.
    fn hold(&self, uid: u32) -> Result<File> {
        if uid == 0 {
            return no(Not::Refused);
        }
        let file =
            OpenOptions::new().create(true).truncate(false).write(true).mode(0o600).open(self.file(uid, "lock"))?;
        let end = Instant::now() + Duration::from_secs(2);
        loop {
            match file.try_lock() {
                Ok(()) => return Ok(file),
                Err(TryLockError::WouldBlock) if Instant::now() < end => std::thread::sleep(Duration::from_millis(50)),
                Err(TryLockError::WouldBlock) => return no(Not::Busy),
                Err(TryLockError::Error(e)) => return Err(e.into()),
            }
        }
    }

    fn state(&self, uid: u32) -> Result<State> {
        read_state(&self.file(uid, "json"))
    }

    fn keep(&self, uid: u32, state: &State) -> Result<()> {
        keep(&self.file(uid, "json"), &serde_json::to_vec_pretty(state)?)
    }

    fn looks(&self, uid: u32, state: &State) -> Result<Vec<Stored>> {
        if state.looks.is_empty() {
            return Ok(Vec::new());
        }
        let sealed = fs::read(self.file(uid, "faces")).context("the faces are gone")?;
        let looks: Vec<Stored> =
            serde_json::from_slice(&self.outside.unseal(uid, &sealed)?).context("the faces are broken")?;
        Ok(looks)
    }

    fn keep_looks(&self, uid: u32, state: &mut State, looks: &[Stored]) -> Result<()> {
        let (sealed, chip) = self.outside.seal(uid, &serde_json::to_vec(looks)?)?;
        keep(&self.file(uid, "faces"), &sealed)?;
        state.chip = chip;
        state.looks = looks.iter().map(|l| l.name.clone()).collect();
        self.keep(uid, state)
    }

    /// Takes the lines out of the login files that nobody here uses any more.
    fn sweep(&self) -> Result<()> {
        for r#for in RISKY {
            let used = fs::read_dir(&self.place.store)?.flatten().any(|entry| {
                let path = entry.path();
                // One that can't be read may well use it.
                path.extension().is_some_and(|e| e == "json") && read_state(&path).map_or(true, |s| s.allowed(r#for))
            });
            if !used {
                self.place.pam.remove(r#for)?;
            }
        }
        Ok(())
    }
}

/// How alike a face must be. Nobody's face came above 0.59 against another
/// person's in the measurements in README.md; what opens more asks for more.
fn closeness(r#for: Use, infrared: bool) -> f32 {
    match (RISKY.contains(&r#for), infrared) {
        (false, true) => 0.55,
        (false, false) => 0.60,
        (true, true) => 0.60,
        (true, false) => 0.64,
    }
}

fn read_state(file: &Path) -> Result<State> {
    match fs::read(file) {
        Ok(bytes) => serde_json::from_slice(&bytes).context("the settings are broken"),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(State::default()),
        Err(e) => Err(e.into()),
    }
}

/// Written beside it and moved into place, so a file is the old or the new one.
fn keep(file: &Path, bytes: &[u8]) -> Result<()> {
    let new = file.with_extension("new");
    let _ = fs::remove_file(&new);
    let mut to = OpenOptions::new().write(true).create_new(true).mode(0o600).open(&new)?;
    to.write_all(bytes)?;
    to.sync_all()?;
    Ok(fs::rename(&new, file)?)
}

#[cfg(test)]
#[path = "broker_tests.rs"]
mod tests;
