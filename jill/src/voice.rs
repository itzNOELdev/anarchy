//! Jill's voice: what of an answer is said aloud, and playing it so that it can
//! be hushed at once.

use crate::speech::RATE;
use anyhow::{Context, Result};
use std::io::{Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, mpsc};
use std::time::Duration;

/// The voices, as the user knows them and as the model does.
const VOICES: &[(&str, &str)] = &[("hazel", "F1"), ("ivy", "F2"), ("juniper", "F3"), ("willow", "F4"), ("olive", "F5")];
const USUAL: &str = "F4";
/// 20 ms of sound, so that hushing her takes no longer.
const FRAME: usize = RATE / 50;
/// The model is let go after this long without a word.
const QUIET: Duration = Duration::from_secs(30);
/// About as much as anybody wants to be read. The card has the rest.
const ENOUGH: usize = 420;

enum Order {
    /// The user has begun to talk, so an answer is on its way.
    Ready,
    Say(u64, Vec<String>),
}

#[derive(Clone)]
pub struct Voice {
    home: PathBuf,
    folder: PathBuf,
    orders: mpsc::Sender<Order>,
    /// Goes up when she is hushed. Whatever was ordered before is not said.
    turn: Arc<AtomicU64>,
    left: Arc<AtomicUsize>,
    /// Somebody is talking, so she waits.
    waits: Arc<AtomicBool>,
    /// Out of a hundred.
    volume: Arc<AtomicUsize>,
    words: Arc<Mutex<String>>,
}

impl Voice {
    /// `heard` is told as she starts and stops speaking.
    pub fn new(home: &Path, root: &Path, heard: impl Fn(bool) + Send + 'static) -> Self {
        let (orders, inbox) = mpsc::channel();
        let voice = Self {
            home: home.to_owned(),
            folder: root.join("voice"),
            orders,
            turn: Arc::default(),
            left: Arc::default(),
            waits: Arc::default(),
            volume: Arc::new(AtomicUsize::new(100)),
            words: Arc::default(),
        };
        let me = voice.clone();
        std::thread::spawn(move || me.work(&inbox, &heard));
        voice
    }

    fn choice(&self, what: &str) -> String {
        let choice = std::fs::read(self.home.join(".config/anarchy/jill.json")).unwrap_or_default();
        let choice: serde_json::Value = serde_json::from_slice(&choice).unwrap_or_default();
        choice[what].as_str().unwrap_or_default().to_owned()
    }

    /// Whether an answer is said: when the user talked, unless they chose
    /// otherwise, and only with a voice to say it in.
    pub fn wanted(&self, talked: bool) -> bool {
        self.folder.join("onnx/vocoder.onnx").exists()
            && match self.choice("speak").as_str() {
                "always" => true,
                "never" => false,
                _ => talked,
            }
    }

    pub fn ready(&self) {
        if self.wanted(true) {
            let _ = self.orders.send(Order::Ready);
        }
    }

    pub fn say(&self, text: &str) {
        let parts = aloud(text);
        if !parts.is_empty() {
            *self.words.lock().unwrap_or_else(|b| b.into_inner()) = parts.join(" ");
            self.left.fetch_add(1, Ordering::SeqCst);
            let _ = self.orders.send(Order::Say(self.turn.load(Ordering::SeqCst), parts));
        }
    }

    pub fn hush(&self) {
        self.turn.fetch_add(1, Ordering::SeqCst);
    }

    pub fn wait(&self, waits: bool) {
        self.waits.store(waits, Ordering::SeqCst);
    }

    pub fn louder(&self, louder: bool) {
        let now = self.volume.load(Ordering::SeqCst);
        self.volume.store(if louder { (now * 2).min(100) } else { (now / 2).max(12) }, Ordering::SeqCst);
    }

    /// What she is saying, or last said.
    pub fn words(&self) -> String {
        self.words.lock().unwrap_or_else(|b| b.into_inner()).clone()
    }

    pub fn speaking(&self) -> bool {
        self.left.load(Ordering::SeqCst) > 0
    }

    fn work(&self, inbox: &mpsc::Receiver<Order>, heard: &dyn Fn(bool)) {
        let mut maker: Option<(String, Maker)> = None;
        loop {
            let order = match inbox.recv_timeout(QUIET) {
                Ok(order) => order,
                Err(mpsc::RecvTimeoutError::Timeout) => {
                    maker = None;
                    match inbox.recv() {
                        Ok(order) => order,
                        Err(_) => return,
                    }
                }
                Err(mpsc::RecvTimeoutError::Disconnected) => return,
            };
            let style = style(&self.choice("voice"));
            if maker.as_ref().is_none_or(|(of, _)| of != style) {
                maker = Maker::start(&self.folder, style)
                    .inspect_err(|e| eprintln!("jill: no voice: {e:#}"))
                    .ok()
                    .map(|m| (style.to_owned(), m));
            }
            let Order::Say(turn, parts) = order else { continue };
            if let Some((_, make)) = &mut maker
                && let Err(e) = self.speak(make, turn, &parts, heard)
            {
                eprintln!("jill: couldn't speak: {e:#}");
                maker = None;
            }
            if self.left.fetch_sub(1, Ordering::SeqCst) == 1 {
                heard(false);
            }
        }
    }

    /// Makes one part while the one before it plays.
    fn speak(&self, maker: &mut Maker, turn: u64, parts: &[String], heard: &dyn Fn(bool)) -> Result<()> {
        let hushed = || self.turn.load(Ordering::SeqCst) != turn;
        if hushed() {
            return Ok(());
        }
        let (sounds, player) = mpsc::sync_channel::<Vec<i16>>(1);
        std::thread::scope(|scope| {
            let playing = scope.spawn(move || -> Result<()> {
                let mut out: Option<Player> = None;
                let mut level = 0.0;
                loop {
                    // Silence while the next part is being made: with nothing at
                    // all to play, the speakers would crackle.
                    let sound = match (player.recv_timeout(Duration::from_millis(5)), &mut out) {
                        (Ok(sound), _) => sound,
                        (Err(mpsc::RecvTimeoutError::Disconnected), _) => break,
                        (Err(_), _) if hushed() => return Ok(()),
                        (Err(_), Some(out)) => {
                            out.write(&[0; FRAME])?;
                            continue;
                        }
                        (Err(_), None) => continue,
                    };
                    if out.is_none() {
                        out = Some(Player::open()?);
                    }
                    let out = out.as_mut().unwrap();
                    for frame in sound.chunks(FRAME) {
                        if hushed() {
                            // Dropping it cuts off what is still in the pipe.
                            return Ok(());
                        }
                        let waits = || self.waits.load(Ordering::SeqCst) && !hushed();
                        let next = if waits() { 0.0 } else { self.volume.load(Ordering::SeqCst) as f32 / 100.0 };
                        out.write(&fade(frame, level, next))?;
                        level = next;
                        // Silence rather than nothing, or the speakers would stall.
                        // Only once faded out: a wait that began during the write
                        // above is met by the next frame.
                        while level == 0.0 && waits() {
                            out.write(&[0; FRAME])?;
                        }
                    }
                }
                if let Some(out) = out {
                    out.finish(&hushed);
                }
                Ok(())
            });
            for (n, part) in parts.iter().enumerate() {
                if hushed() {
                    break;
                }
                let mut sound = maker.make(part)?;
                // A breath between sentences.
                sound.extend(std::iter::repeat_n(0, RATE / 4));
                if n == 0 {
                    heard(true);
                }
                if sounds.send(sound).is_err() {
                    break;
                }
            }
            drop(sounds);
            playing.join().map_err(|_| anyhow::anyhow!("the player broke"))?
        })
    }
}

/// Goes from one loudness to another within the frame: a sudden step, as when
/// she stops for somebody in the middle of a word, is heard as a click.
fn fade(frame: &[i16], from: f32, to: f32) -> Vec<i16> {
    let step = (to - from) / frame.len() as f32;
    frame.iter().enumerate().map(|(n, s)| (f32::from(*s) * (from + step * (n + 1) as f32)) as i16).collect()
}

fn style(voice: &str) -> &'static str {
    VOICES.iter().find(|(name, _)| *name == voice).map_or(USUAL, |(_, style)| *style)
}

/// Lets the user hear a voice before choosing it.
pub fn hear(root: &Path, voice: &str) -> Result<()> {
    let sound = Maker::start(&root.join("voice"), style(voice))?.make("Hi! I'm Jill. What can I do?")?;
    let mut out = Player::open()?;
    out.write(&sound)?;
    out.finish(&|| false);
    Ok(())
}

fn dies_with_us(command: &mut Command) -> &mut Command {
    // SAFETY: prctl only sets a flag on the new process, and is safe after fork.
    unsafe {
        command.pre_exec(|| {
            libc::prctl(libc::PR_SET_PDEATHSIG, libc::SIGKILL);
            Ok(())
        })
    }
}

struct Maker(Child);

impl Maker {
    fn start(folder: &Path, style: &str) -> Result<Self> {
        let mut command = Command::new(std::env::current_exe()?);
        command.arg("speech").arg(folder).arg(style).stdin(Stdio::piped()).stdout(Stdio::piped());
        Ok(Self(dies_with_us(&mut command).spawn()?))
    }

    fn make(&mut self, text: &str) -> Result<Vec<i16>> {
        writeln!(self.0.stdin.as_mut().unwrap(), "{text}")?;
        let out = self.0.stdout.as_mut().unwrap();
        let mut count = [0; 4];
        out.read_exact(&mut count).context("The voice didn't load")?;
        let mut sound = vec![0; u32::from_le_bytes(count) as usize * 2];
        out.read_exact(&mut sound)?;
        Ok(sound.as_chunks::<2>().0.iter().map(|b| i16::from_le_bytes(*b)).collect())
    }
}

impl Drop for Maker {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

struct Player(Child);

impl Player {
    fn open() -> Result<Self> {
        let mut command = Command::new("pw-play");
        let rate = RATE.to_string();
        command
            .args(["--raw", "--rate", &rate, "--channels", "1", "--format", "s16", "--latency", "40ms", "-"])
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        // It is let go by the thread that opened it, which outlives it.
        let child = command.spawn().context("The speakers didn't open")?;
        // A pipe holds most of a second, which would be played after a hush.
        // SAFETY: the file is open for as long as the child is.
        unsafe { libc::fcntl(child.stdin.as_ref().unwrap().as_raw_fd(), libc::F_SETPIPE_SZ, 4096) };
        Ok(Self(child))
    }

    fn write(&mut self, sound: &[i16]) -> Result<()> {
        let bytes: Vec<u8> = sound.iter().flat_map(|s| s.to_le_bytes()).collect();
        self.0.stdin.as_mut().unwrap().write_all(&bytes).context("The speakers stopped")
    }

    /// Lets it play what it still has.
    fn finish(mut self, hushed: &dyn Fn() -> bool) {
        self.0.stdin = None;
        for _ in 0..50 {
            if hushed() || !matches!(self.0.try_wait(), Ok(None)) {
                break;
            }
            std::thread::sleep(Duration::from_millis(20));
        }
    }
}

impl Drop for Player {
    fn drop(&mut self) {
        let _ = self.0.kill();
        let _ = self.0.wait();
    }
}

/// The part of an answer that is worth hearing, a sentence at a time: no code,
/// tables or addresses, and not all of a long one.
fn aloud(text: &str) -> Vec<String> {
    let (mut parts, mut length, mut left_out, mut code) = (Vec::<String>::new(), 0, false, false);
    for line in text.lines() {
        let line = line.trim();
        if line.starts_with("```") {
            code = !code;
            left_out = true;
            continue;
        }
        if code || line.starts_with('|') {
            left_out = true;
            continue;
        }
        let line = line.trim_start_matches(['#', '-', '*', '>', ' ']);
        for sentence in sentences(&plain(line)) {
            if length > 0 && length + sentence.len() > ENOUGH {
                left_out = true;
                break;
            }
            length += sentence.len();
            parts.push(sentence);
        }
    }
    if left_out {
        parts.push(if parts.is_empty() { "It's on the card." } else { "The rest is on the card." }.into());
    }
    parts
}

/// Without Markdown and what the voice trips over.
fn plain(line: &str) -> String {
    let mut out = String::new();
    let mut rest = line;
    // [words](address) is read as its words.
    while let Some(open) = rest.find("](") {
        let Some(close) = rest[open..].find(')') else { break };
        out += &rest[..open];
        rest = &rest[open + close + 1..];
    }
    out += rest;
    let words: Vec<String> = out
        .split_whitespace()
        .map(|w| {
            if w.contains("://") {
                "a link".into()
            } else {
                w.replace(['*', '`', '[', ']', '"', '“', '”', '|'], "")
            }
        })
        .map(|w| w.replace(['_', '/', '\\', '~', '→'], " ").replace(['’', '‘'], "'").replace(['—', '–'], "-"))
        .collect();
    let spoken = words.join(" ");
    spoken.split_whitespace().filter(|w| w.chars().any(char::is_alphanumeric)).collect::<Vec<_>>().join(" ")
}

/// Splits after a full stop, question or exclamation mark that ends a word.
fn sentences(line: &str) -> Vec<String> {
    let (mut all, mut now) = (vec![], String::new());
    for word in line.split(' ').filter(|w| !w.is_empty()) {
        if !now.is_empty() {
            now.push(' ');
        }
        now += word;
        let short = word.len() < 4 && word.ends_with('.') || word.eq_ignore_ascii_case("e.g.");
        // A very short one runs into the next, or it would sound clipped.
        if word.ends_with(['.', '!', '?']) && !short && now.len() > 12 || now.len() > 280 {
            all.push(std::mem::take(&mut now));
        }
    }
    if !now.is_empty() {
        if !now.ends_with(['.', '!', '?', ':', ',', ';']) {
            now.push('.');
        }
        all.push(now);
    }
    all
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_answer_is_read_without_its_markup() {
        assert_eq!(
            aloud("Done. I added `butter` to **Documents/list.txt**.\n\nSee [the page](https://example.org/a)"),
            ["Done. I added butter to Documents list.txt.", "See the page."]
        );
        assert_eq!(aloud("Here it is:\n| a | b |\n|---|---|"), ["Here it is:", "The rest is on the card."]);
        assert_eq!(aloud("```\nrm -r x\n```"), ["It's on the card."]);
        assert!(aloud(" \n---\n").is_empty());
    }

    #[test]
    fn stopping_and_going_on_leave_no_step() {
        let out = fade(&[10_000; FRAME], 1.0, 0.0);
        assert!(out[0] > 9_900 && out[FRAME - 1] == 0 && out.windows(2).all(|w| w[0] - w[1] < 20));
        assert_eq!(fade(&[10_000; FRAME], 1.0, 1.0), [10_000; FRAME]);
    }

    #[test]
    fn a_long_answer_is_cut_short() {
        let said = aloud(&"This is one more sentence of the answer. ".repeat(40));
        assert!(said.len() < 14 && said.last().unwrap() == "The rest is on the card.", "{said:?}");
    }
}
