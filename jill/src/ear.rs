//! Jill's hearing. The microphone is open only while the user holds the talk
//! key or is in a hands-free conversation, and what it hears stays in memory
//! until it is turned into text on this computer.

use crate::hub::Hub;
use crate::words::{self, Heard, Reply};
use anyhow::{Context, Result, bail};
use std::io::Read;
use std::os::unix::process::CommandExt;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

const RATE: usize = 16_000;
/// 20 ms of sound, the least that is looked at.
const FRAME: usize = RATE / 50;
/// A pause this long ends a turn. One inside a sentence measured 1.4 s.
const PAUSE: usize = 90;
/// Speech for this long is somebody talking rather than a click.
const ONSET: usize = 6;
/// Kept from before the speech, whose first sound is often too soft to notice.
const BEFORE: usize = 20;
/// Nothing said for this long ends a hands-free conversation.
const LONELY: Duration = Duration::from_secs(8);
/// The longest turn, and the longest the key can be held.
const LONGEST: usize = 50 * 120;

#[derive(Clone, Copy, PartialEq)]
pub enum Key {
    /// Held, and let go.
    Down,
    Up,
    /// Pressed and let go at once.
    Tap,
}

struct Session {
    hands_free: bool,
    /// The key was let go: what has been said so far is all.
    finish: AtomicBool,
    /// Closed without using what was said.
    drop: AtomicBool,
}

#[derive(Default)]
pub struct Ear {
    session: Mutex<Option<Arc<Session>>>,
}

impl Ear {
    pub fn key(self: &Arc<Self>, hub: &Arc<Hub>, key: Key) {
        let mut session = self.session.lock().unwrap_or_else(|b| b.into_inner());
        match (&*session, key) {
            (Some(now), Key::Up) if !now.hands_free => now.finish.store(true, Ordering::SeqCst),
            // A tap ends the conversation another tap began.
            (Some(now), Key::Tap) => now.drop.store(true, Ordering::SeqCst),
            (None, Key::Down | Key::Tap) => {
                let new = Arc::new(Session {
                    hands_free: key == Key::Tap,
                    finish: AtomicBool::new(false),
                    drop: AtomicBool::new(false),
                });
                *session = Some(new.clone());
                let (ear, hub) = (self.clone(), hub.clone());
                std::thread::spawn(move || {
                    if let Err(e) = listen(&hub, &new) {
                        hub.trouble(&format!("{e:#}"));
                    }
                    hub.hold(false);
                    hub.hears("");
                    *ear.session.lock().unwrap_or_else(|b| b.into_inner()) = None;
                });
            }
            _ => {}
        }
    }

    /// Closes the microphone.
    pub fn close(&self) {
        if let Some(now) = &*self.session.lock().unwrap_or_else(|b| b.into_inner()) {
            now.drop.store(true, Ordering::SeqCst);
        }
    }
}

struct Microphone(Child);

impl Microphone {
    fn open() -> Result<Self> {
        let mut command = Command::new("pw-record");
        command
            .args(["--raw", "--rate", "16000", "--channels", "1", "--format", "s16", "--latency", "20ms", "-"])
            .stdout(Stdio::piped())
            .stderr(Stdio::null());
        // SAFETY: prctl only sets a flag on the new process, and is safe after fork.
        unsafe {
            command.pre_exec(|| {
                libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGTERM);
                Ok(())
            });
        }
        Ok(Self(command.spawn().context("The microphone didn't open")?))
    }

    fn frame(&mut self) -> Result<Vec<i16>> {
        let mut bytes = [0u8; FRAME * 2];
        self.0.stdout.as_mut().unwrap().read_exact(&mut bytes).context("The microphone stopped")?;
        Ok(bytes.as_chunks::<2>().0.iter().map(|b| i16::from_le_bytes(*b)).collect())
    }
}

impl Drop for Microphone {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

/// Tells speech from the room, by how much louder it is than the room has been.
struct Loudness {
    room: f32,
}

impl Loudness {
    fn new() -> Self {
        Self { room: -60.0 }
    }

    fn speech(&mut self, frame: &[i16]) -> bool {
        let power = frame.iter().map(|s| (f32::from(*s) / 32768.0).powi(2)).sum::<f32>() / frame.len() as f32;
        let level = 10.0 * power.max(1e-10).log10();
        // The room is quick to be found quieter, and slow to be found louder.
        self.room += (level - self.room) * if level < self.room { 0.2 } else { 0.002 };
        self.room = self.room.clamp(-75.0, -30.0);
        level > self.room + 12.0 && level > -52.0
    }
}

enum Turn {
    /// What was said, and the question that was open when it began.
    Said(Vec<i16>, Option<u64>),
    Silence,
    Dropped,
}

/// Records until the user has finished one turn.
fn turn(hub: &Hub, mic: &mut Microphone, loud: &mut Loudness, session: &Session) -> Result<Turn> {
    let mut sound: Vec<i16> = vec![];
    let (mut talking, mut quiet, mut begun) = (0, 0, false);
    let mut since = Instant::now();
    let mut asked = None;
    hub.hears("listening");
    loop {
        let frame = mic.frame()?;
        if session.drop.load(Ordering::SeqCst) {
            return Ok(Turn::Dropped);
        }
        let speech = loud.speech(&frame);
        sound.extend(frame);
        talking = if speech { talking + 1 } else { 0 };
        quiet = if speech { 0 } else { quiet + 1 };
        if !begun && talking >= ONSET {
            begun = true;
            asked = hub.open_question();
            hub.hears("hearing");
            // She does nothing new until it is clear what was said.
            hub.hold(true);
        }
        let over = sound.len() >= LONGEST * FRAME;
        if !session.hands_free {
            if session.finish.load(Ordering::SeqCst) || over {
                return Ok(if begun { Turn::Said(sound, asked) } else { Turn::Silence });
            }
            continue;
        }
        if begun {
            if quiet >= PAUSE || over {
                return Ok(Turn::Said(sound, asked));
            }
        } else {
            let extra = sound.len().saturating_sub(BEFORE * FRAME);
            sound.drain(..extra);
            if hub.busy() {
                since = Instant::now();
            } else if since.elapsed() >= LONELY {
                return Ok(Turn::Silence);
            }
        }
    }
}

fn listen(hub: &Arc<Hub>, session: &Session) -> Result<()> {
    let mut mic = Microphone::open()?;
    let mut loud = Loudness::new();
    loop {
        let (sound, asked) = match turn(hub, &mut mic, &mut loud, session)? {
            Turn::Said(sound, asked) => (sound, asked),
            Turn::Silence | Turn::Dropped => return Ok(()),
        };
        hub.hears("reading");
        if !session.hands_free {
            drop(mic);
            return understand(hub, &text(&sound)?, asked).map(|_| ());
        }
        // What is said meanwhile waits in the pipe.
        if !understand(hub, &text(&sound)?, asked)? {
            return Ok(());
        }
    }
}

/// Acts on what was said. False ends the conversation.
fn understand(hub: &Hub, said: &str, asked: Option<u64>) -> Result<bool> {
    if let Some(question) = hub.open_question() {
        match words::reply(said) {
            // Said before she had asked, so it was not about this.
            Reply::Yes | Reply::YesToAll if asked != Some(question) => hub.notice("yes-or-no"),
            Reply::Yes => hub.answer(question, "once"),
            Reply::YesToAll => hub.answer(question, "task"),
            Reply::No => hub.answer(question, "no"),
            Reply::Unclear if words::heard(said, true) == Heard::Nothing => {}
            Reply::Unclear => hub.notice("yes-or-no"),
        }
        hub.hold(false);
        return Ok(true);
    }
    let busy = hub.busy();
    match words::heard(said, busy) {
        Heard::Nothing | Heard::CarryOn => {
            hub.notice("");
            hub.hold(false);
        }
        Heard::Stop => {
            hub.notice("");
            hub.stop();
            hub.hold(false);
            return Ok(busy);
        }
        Heard::Wait => hub.notice("waiting"),
        // Held until the user says which.
        Heard::Unclear => hub.notice("stop-or-go"),
        Heard::Bye => return Ok(false),
        Heard::Words => {
            hub.notice("");
            hub.hold(false);
            hub.ask(said.to_owned());
        }
    }
    Ok(true)
}

/// Turns sound into text with the model the user dictates with.
fn text(sound: &[i16]) -> Result<String> {
    let folder = PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").context("no runtime folder")?).join("anarchy-jill");
    std::fs::create_dir_all(&folder)?;
    let file = folder.join("heard.wav");
    std::fs::write(&file, wav(sound))?;
    let out = Command::new("anarchy-dictation-daemon").arg("--read").arg(&file).stderr(Stdio::null()).output();
    std::fs::remove_file(&file)?;
    let out = out.context("Speech recognition didn't start")?;
    if !out.status.success() {
        bail!("I couldn't turn that into words. Check that dictation works");
    }
    Ok(read(&String::from_utf8_lossy(&out.stdout)))
}

/// The words are what follows the empty line after Voxtype's own report.
fn read(out: &str) -> String {
    out.split_once("\n\n").map_or("", |(_, said)| said).split_whitespace().collect::<Vec<_>>().join(" ")
}

fn wav(sound: &[i16]) -> Vec<u8> {
    let bytes = sound.len() as u32 * 2;
    let rate = RATE as u32;
    let mut out = b"RIFF".to_vec();
    out.extend((36 + bytes).to_le_bytes());
    out.extend(b"WAVEfmt ");
    out.extend(16u32.to_le_bytes());
    for half in [1u16, 1] {
        out.extend(half.to_le_bytes());
    }
    out.extend(rate.to_le_bytes());
    out.extend((rate * 2).to_le_bytes());
    for half in [2u16, 16] {
        out.extend(half.to_le_bytes());
    }
    out.extend(b"data");
    out.extend(bytes.to_le_bytes());
    out.extend(sound.iter().flat_map(|s| s.to_le_bytes()));
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_words_are_taken_from_the_report() {
        assert_eq!(read("Loading audio file: \"x\"\nVAD: 1.08s speech\n\nFront, center\n"), "Front, center");
        assert_eq!(read("VAD: 0.00s speech\nNo speech detected, skipping transcription.\n"), "");
    }

    #[test]
    fn speech_stands_out_from_a_steady_room() {
        let mut loud = Loudness::new();
        let tone =
            |level: f32| (0..FRAME).map(|i| ((i as f32 * 0.4).sin() * level * 32767.0) as i16).collect::<Vec<_>>();
        // A fan is not speech for longer than it takes to get used to it.
        let fan = (0..500).filter(|_| loud.speech(&tone(0.004))).count();
        assert!(fan < 50, "{fan}");
        assert!((0..50).all(|_| loud.speech(&tone(0.08))));
        assert!(!loud.speech(&tone(0.004)));
    }
}
