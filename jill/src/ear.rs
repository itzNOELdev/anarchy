//! Jill's hearing. The microphone is open only while the user holds the talk
//! key or is in a hands-free conversation, and what it hears stays in memory
//! until it is turned into text on this computer.

use crate::echo::{self, Canceller};
use crate::hub::Hub;
use crate::words::{self, Heard, Reply};
use anyhow::{Context, Result, bail};
use std::io::Read;
use std::os::unix::net::UnixStream;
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
/// Longer over her own voice, of which a little is always left.
const ONSET_OVER_HER: usize = 8;
/// Kept from before the speech, whose first sound is often too soft to notice.
const BEFORE: usize = 20;
/// Nothing said for this long ends a hands-free conversation.
const LONELY: Duration = Duration::from_secs(8);
/// Asked whether to go on speaking, she does if nobody minds for this long.
const UNSURE: Duration = Duration::from_secs(3);
/// The longest turn, and the longest the key can be held.
const LONGEST: usize = 50 * 120;

#[derive(Clone, Copy, PartialEq)]
pub enum Key {
    /// Held, and let go.
    Down,
    Up,
    /// Pressed and let go at once.
    Tap,
    /// Not a key: her name was heard.
    Name,
}

struct Session {
    hands_free: bool,
    named: bool,
    /// The key was let go: what has been said so far is all.
    finish: AtomicBool,
    /// Closed without using what was said.
    drop: AtomicBool,
    /// One request was sent in this conversation.
    one_done: AtomicBool,
}

#[derive(Default)]
pub struct Ear {
    session: Mutex<Option<Arc<Session>>>,
}

impl Ear {
    pub fn key(self: &Arc<Self>, hub: &Arc<Hub>, key: Key) {
        // Not when she says it herself.
        if key == Key::Name && hub.voice().is_some_and(|v| v.speaking() && v.words().contains("Jill")) {
            return;
        }
        if key != Key::Up {
            hub.hush();
            hub.clear_throat();
        }
        let mut session = self.session.lock().unwrap_or_else(|b| b.into_inner());
        match (&*session, key) {
            (Some(now), Key::Up) if !now.hands_free => now.finish.store(true, Ordering::SeqCst),
            // A tap ends the conversation another tap began.
            (Some(now), Key::Tap) => now.drop.store(true, Ordering::SeqCst),
            (None, Key::Down | Key::Tap | Key::Name) => {
                let new = Arc::new(Session {
                    hands_free: key != Key::Down,
                    named: key == Key::Name,
                    finish: AtomicBool::new(false),
                    drop: AtomicBool::new(false),
                    one_done: AtomicBool::new(false),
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

pub struct Microphone {
    sound: Box<dyn Read + Send>,
    /// None when the listener for her name lends its own.
    recorder: Option<Child>,
}

impl Microphone {
    pub fn open(cancelled: bool) -> Result<Self> {
        let mut command = Command::new("pw-record");
        if cancelled {
            command.args(["--target", echo::MICROPHONE]);
        }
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
        let mut recorder = command.spawn().context("The microphone didn't open")?;
        Ok(Self { sound: Box::new(recorder.stdout.take().unwrap()), recorder: Some(recorder) })
    }

    /// What was said right after her name, and before.
    fn lent() -> Result<Self> {
        let sound = UnixStream::connect(runtime()?.join("name.sock"))?;
        sound.set_read_timeout(Some(Duration::from_secs(2)))?;
        Ok(Self { sound: Box::new(sound), recorder: None })
    }

    pub fn frame(&mut self) -> Result<Vec<i16>> {
        let mut bytes = [0u8; FRAME * 2];
        self.sound.read_exact(&mut bytes).context("The microphone stopped")?;
        Ok(bytes.as_chunks::<2>().0.iter().map(|b| i16::from_le_bytes(*b)).collect())
    }
}

impl Drop for Microphone {
    fn drop(&mut self) {
        if let Some(recorder) = &mut self.recorder {
            let _ = recorder.kill();
            let _ = recorder.wait();
        }
    }
}

/// Tells speech from the room, by how much louder it is than the room has been.
pub struct Loudness {
    room: f32,
}

impl Loudness {
    pub fn new() -> Self {
        Self { room: -60.0 }
    }

    /// The level, and how far above the room's it is.
    fn level(&mut self, frame: &[i16]) -> (f32, f32) {
        let power = frame.iter().map(|s| (f32::from(*s) / 32768.0).powi(2)).sum::<f32>() / frame.len() as f32;
        let level = 10.0 * power.max(1e-10).log10();
        // The room is quick to be found quieter, and slow to be found louder.
        self.room += (level - self.room) * if level < self.room { 0.2 } else { 0.002 };
        self.room = self.room.clamp(-75.0, -30.0);
        (level, level - self.room)
    }

    fn speech(&mut self, frame: &[i16]) -> bool {
        let (level, above) = self.level(frame);
        above > 12.0 && level > -52.0
    }

    /// Anything that could be somebody across the room.
    pub fn stirs(&mut self, frame: &[i16]) -> bool {
        let (level, above) = self.level(frame);
        above > 7.0 && level > -62.0
    }
}

enum Turn {
    /// What was said, the question that was open when it began, and whether it
    /// was said over her.
    Said(Vec<i16>, Option<u64>, bool),
    Silence,
    Dropped,
}

/// Records until the user has finished one turn.
fn turn(hub: &Hub, mic: &mut Microphone, loud: &mut Loudness, session: &Session, cancelled: bool) -> Result<Turn> {
    let mut sound: Vec<i16> = vec![];
    let (mut talking, mut quiet, mut begun) = (0, 0, false);
    let start = Instant::now();
    let mut since = start;
    let mut asked = None;
    let (mut deaf, mut over_her, mut saw_busy) = (0u32, false, false);
    hub.hears("listening");
    loop {
        let frame = mic.frame()?;
        if session.drop.load(Ordering::SeqCst) {
            return Ok(Turn::Dropped);
        }
        // Without the canceller her own voice comes back, and a moment after.
        if session.hands_free && !begun && !cancelled {
            deaf = if hub.speaking() { 15 } else { deaf.saturating_sub(1) };
            if deaf > 0 {
                sound.clear();
                since = Instant::now();
                continue;
            }
        }
        let speech = loud.speech(&frame);
        sound.extend(frame);
        // A word such as "stop" has a gap in it.
        talking = if speech { talking + 1 } else { usize::saturating_sub(talking, 1) };
        quiet = if speech { 0 } else { quiet + 1 };
        let hers = hub.speaking();
        if !begun && talking >= if hers { ONSET_OVER_HER } else { ONSET } {
            begun = true;
            over_her = hers;
            asked = hub.open_question();
            hub.hears("hearing");
            // She does nothing new until it is clear what was said.
            hub.hold(true);
        }
        let over = sound.len() >= LONGEST * FRAME;
        if !session.hands_free {
            if session.finish.load(Ordering::SeqCst) || over {
                return Ok(if begun { Turn::Said(sound, asked, over_her) } else { Turn::Silence });
            }
            continue;
        }
        if begun {
            if quiet >= PAUSE || over {
                return Ok(Turn::Said(sound, asked, over_her));
            }
        } else {
            let extra = sound.len().saturating_sub(BEFORE * FRAME);
            sound.drain(..extra);
            if hers && !hub.busy() && hub.unsure() && start.elapsed() >= UNSURE {
                hub.notice("");
                hub.hold(false);
            }
            if hub.busy() || hers {
                saw_busy = true;
                since = Instant::now();
            } else if session.one_done.load(Ordering::SeqCst) && !crate::minds::keep_listening(&hub.home) {
                if hub.open_question().is_some() {
                    since = Instant::now();
                } else if saw_busy || since.elapsed() >= Duration::from_millis(500) {
                    return Ok(Turn::Silence);
                }
            } else if since.elapsed() >= LONELY {
                return Ok(Turn::Silence);
            }
        }
    }
}

pub fn runtime() -> Result<PathBuf> {
    Ok(PathBuf::from(std::env::var_os("XDG_RUNTIME_DIR").context("no runtime folder")?).join("anarchy-jill"))
}

/// Has her speak through the canceller for as long as it is there.
struct Cancelled<'a> {
    hub: &'a Hub,
    /// Gone with this.
    _canceller: Canceller,
}

impl<'a> Cancelled<'a> {
    /// Nothing if she has no voice, or it did not start: then she is not
    /// listened over.
    fn start(hub: &'a Hub) -> Option<Self> {
        let voice = hub.voice().filter(|v| v.wanted(true))?;
        let canceller =
            runtime().and_then(|folder| Canceller::start(&folder)).inspect_err(|e| eprintln!("jill: {e:#}"));
        voice.cancel_echo(canceller.is_ok());
        Some(Self { hub, _canceller: canceller.ok()? })
    }
}

impl Drop for Cancelled<'_> {
    fn drop(&mut self) {
        if let Some(voice) = self.hub.voice() {
            voice.cancel_echo(false);
            // What she was saying would be cut off with it.
            voice.hush();
        }
    }
}

fn listen(hub: &Arc<Hub>, session: &Session) -> Result<()> {
    if session.named {
        let mut mic = Microphone::lent()?;
        match turn(hub, &mut mic, &mut Loudness::new(), session, false)? {
            Turn::Said(sound, asked, _) => {
                drop(mic);
                hub.hears("reading");
                if !understand(hub, &text(&sound, "heard.wav")?, asked, false, &session.one_done)? {
                    return Ok(());
                }
            }
            Turn::Silence | Turn::Dropped => return Ok(()),
        }
    }
    let cancelled = if session.hands_free { Cancelled::start(hub) } else { None };
    let mut mic = Microphone::open(cancelled.is_some())?;
    let mut loud = Loudness::new();
    loop {
        let (sound, asked, over_her) = match turn(hub, &mut mic, &mut loud, session, cancelled.is_some())? {
            Turn::Said(sound, asked, over_her) => (sound, asked, over_her),
            Turn::Silence | Turn::Dropped => return Ok(()),
        };
        hub.hears("reading");
        if !session.hands_free {
            drop(mic);
            return understand(hub, &text(&sound, "heard.wav")?, asked, over_her, &session.one_done).map(|_| ());
        }
        // What is said meanwhile waits in the pipe.
        if !understand(hub, &text(&sound, "heard.wav")?, asked, over_her, &session.one_done)? {
            return Ok(());
        }
    }
}

/// Acts on what was said. False ends the conversation.
fn understand(hub: &Hub, said: &str, asked: Option<u64>, over_her: bool, one_done: &AtomicBool) -> Result<bool> {
    let echo = over_her && hub.voice().is_some_and(|v| words::echo(said, &v.words()));
    if let Some(question) = hub.open_question() {
        let allow_voice = crate::minds::approve_aloud(&hub.home);
        match words::reply(said) {
            // Said before she had asked, so it was not about this, or by herself.
            Reply::Yes | Reply::YesToAll if echo || asked != Some(question) => hub.notice("yes-or-no"),
            Reply::Yes | Reply::YesToAll if !allow_voice => hub.notice("use-button"),
            Reply::Yes => hub.answer(question, "once"),
            Reply::YesToAll => hub.answer(question, "task"),
            Reply::No => hub.answer(question, "no"),
            Reply::Unclear if echo || words::heard(said, true) == Heard::Nothing => {}
            Reply::Unclear => hub.notice("yes-or-no"),
        }
        hub.hold(false);
        return Ok(true);
    }
    let busy = hub.busy();
    let heard = match said {
        // A short word said over her can lose too much to be read.
        "" if over_her => Heard::Unclear,
        _ if over_her => words::over_her(said, busy),
        _ => words::heard(said, busy),
    };
    match heard {
        Heard::Words | Heard::Unclear if echo => hub.hold(false),
        Heard::Quieter | Heard::Louder => {
            if let Some(voice) = hub.voice() {
                voice.louder(heard == Heard::Louder);
            }
            hub.hold(false);
        }
        Heard::Skip => {
            hub.hush();
            hub.hold(false);
        }
        Heard::Nothing | Heard::CarryOn => {
            hub.notice("");
            hub.hold(false);
        }
        Heard::Stop => {
            hub.notice("");
            hub.stop();
            hub.hold(false);
            return Ok(busy || over_her);
        }
        Heard::Wait => hub.notice("waiting"),
        // Held until the user says which.
        Heard::Unclear => hub.notice("stop-or-go"),
        Heard::Bye => return Ok(false),
        Heard::Words => {
            hub.notice("");
            hub.hold(false);
            one_done.store(true, Ordering::SeqCst);
            hub.ask(said.to_owned(), true);
        }
    }
    Ok(true)
}

/// Dictation skips what is faint and misreads what is nearly so, as from a
/// microphone turned down low.
fn louder(sound: &[i16]) -> Vec<i16> {
    let peak = f32::from(sound.iter().map(|s| s.saturating_abs()).max().unwrap_or(0).max(1));
    let gain = (16384.0 / peak).clamp(1.0, 16.0);
    sound.iter().map(|s| (f32::from(*s) * gain) as i16).collect()
}

/// Turns sound into text with the model the user dictates with.
pub fn text(sound: &[i16], name: &str) -> Result<String> {
    let folder = runtime()?;
    std::fs::create_dir_all(&folder)?;
    let file = folder.join(name);
    std::fs::write(&file, wav(&louder(sound)))?;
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
