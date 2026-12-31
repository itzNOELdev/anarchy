//! Listens for "Hey Jill", in a process of its own that runs only while the
//! user wants it. Nothing it hears is kept or leaves it: each 80 ms gives one
//! score. After a high one the dictation model reads those two seconds, since
//! "Hey Joe" scores as high, and her name opens a conversation as two taps of
//! the key would.
//!
//! The model was trained with LiveKit WakeWord. It is fed what it gave back for
//! the sound before, and starts from two seconds of silence, as in its training.

use crate::ear::{self, Loudness, Microphone};
use crate::{speech, words};
use anyhow::{Context, Result};
use ort::session::{Session, SessionInputValue};
use ort::value::{DynValue, Tensor, TensorElementType, ValueType};
use std::io::Write;
use std::os::unix::net::UnixListener;
use std::process::Command;
use std::time::{Duration, Instant};

const MODEL: &[u8] = include_bytes!("../data/hey_jill.onnx");
/// 80 ms.
const STEP: usize = 1280;
/// Low enough for a voice unlike those it was trained on: what else scores this
/// high is turned away by the words.
const SURE: f32 = 0.5;
/// Goes on listening for this many steps after the room is quiet again, and
/// starts with this many from before it stirred.
const AFTER: usize = 15;
const BEFORE: usize = 6;
/// "Hey Jill" and a little before it.
const NAME: usize = STEP * 25;
/// Her helper starts and her card opens well within this.
const OPENS: Duration = Duration::from_secs(4);

type State = Vec<(String, DynValue)>;

struct Listener {
    session: Session,
    state: State,
}

impl Listener {
    fn new() -> Result<Self> {
        let session = speech::engine()?.builder(1)?.commit_from_memory(MODEL).map_err(speech::wrong)?;
        // The engine has its own copy now, so the pages of this one can go.
        let page = 4096 - MODEL.as_ptr() as usize % 4096;
        // SAFETY: whole pages of a read-only part of this program, which come
        // back from its file if they are ever read again.
        unsafe { libc::madvise(MODEL.as_ptr().add(page) as *mut _, (MODEL.len() - page) & !4095, libc::MADV_DONTNEED) };
        let mut state = vec![];
        for input in session.inputs().iter().filter(|i| i.name() != "chunk") {
            let ValueType::Tensor { ty, shape, .. } = input.dtype() else { continue };
            let count = shape.iter().product::<i64>() as usize;
            let zeros = if *ty == TensorElementType::Int64 {
                Tensor::from_array((shape.to_vec(), vec![0i64; count])).map_err(speech::wrong)?.into_dyn()
            } else {
                Tensor::from_array((shape.to_vec(), vec![0f32; count])).map_err(speech::wrong)?.into_dyn()
            };
            state.push((input.name().to_owned(), zeros));
        }
        let mut listener = Self { session, state };
        for _ in 0..25 {
            listener.score(&[0; STEP])?;
        }
        Ok(listener)
    }

    fn score(&mut self, sound: &[i16]) -> Result<f32> {
        let sound: Vec<f32> = sound.iter().map(|s| f32::from(*s) / 32768.0).collect();
        let chunk = Tensor::from_array((vec![1, STEP as i64], sound)).map_err(speech::wrong)?;
        let mut inputs: Vec<(String, SessionInputValue)> = vec![("chunk".into(), chunk.into())];
        inputs.extend(self.state.drain(..).map(|(name, value)| (name, value.into())));
        let names: Vec<String> = inputs[1..].iter().map(|(name, _)| name.clone()).collect();
        let mut out = self.session.run(inputs).map_err(speech::wrong)?;
        for name in names {
            let next = out.remove(format!("{name}_out")).context("not a listening model")?;
            self.state.push((name, next));
        }
        let score = out.get("score").context("not a listening model")?;
        Ok(score.try_extract_tensor::<f32>().map_err(speech::wrong)?.1.first().copied().unwrap_or(0.0))
    }
}

/// Listens until it is stopped.
pub fn run() -> Result<()> {
    let mut listener = Listener::new()?;
    let mut mic = Microphone::open(false)?;
    let mut heard: Vec<i16> = vec![];
    let (mut room, mut left) = (Loudness::new(), 0);
    loop {
        let mut stirs = false;
        for _ in 0..4 {
            let frame = mic.frame()?;
            stirs |= room.stirs(&frame);
            heard.extend(frame);
        }
        let extra = heard.len().saturating_sub(NAME);
        heard.drain(..extra);
        // A quiet room costs next to nothing.
        let steps = match (stirs, left) {
            (true, 0) => BEFORE,
            (false, 0) => continue,
            _ => 1,
        };
        left = if stirs { AFTER } else { left - 1 };
        let mut score = 0f32;
        for step in heard[heard.len().saturating_sub(steps * STEP)..].as_chunks::<STEP>().0 {
            score = score.max(listener.score(step)?);
        }
        if score < SURE {
            continue;
        }
        // Whoever is at a locked screen may not be the user. 1 is unlocked.
        let locked = Command::new("reynard-hyprland-session-locked").status();
        if locked.is_ok_and(|s| s.code() == Some(1)) {
            // The score can be high before her name is quite over.
            for _ in 0..3 {
                if words::named(&ear::text(&heard, "name.wav")?) {
                    hand_over(&mut mic, &heard)?;
                    break;
                }
                for _ in 0..10 {
                    heard.extend(mic.frame()?);
                }
            }
        }
        // The same words would score high for a while yet.
        heard.clear();
        for _ in 0..25 {
            listener.score(&[0; STEP])?;
        }
    }
}

/// Opens a conversation that begins with what was just said, so that nobody
/// has to wait between her name and the request.
fn hand_over(mic: &mut Microphone, heard: &[i16]) -> Result<()> {
    let path = ear::runtime()?.join("name.sock");
    let _ = std::fs::remove_file(&path);
    let listener = UnixListener::bind(&path)?;
    listener.set_nonblocking(true)?;
    let mut open = Command::new("reynard-jill-open").arg("--wake").spawn()?;
    let bytes = |sound: &[i16]| sound.iter().flat_map(|s| s.to_le_bytes()).collect::<Vec<_>>();
    let (mut waiting, since) = (bytes(heard), Instant::now());
    let mut ear = None;
    while ear.is_some() || since.elapsed() < OPENS {
        waiting.extend(bytes(&mic.frame()?));
        if ear.is_none() {
            ear = listener.accept().ok().map(|(stream, _)| stream);
        }
        if let Some(ear) = &mut ear
            && ear.write_all(&std::mem::take(&mut waiting)).is_err()
        {
            // She has heard the first request, and listens for herself now.
            break;
        }
    }
    let _ = open.wait();
    let _ = std::fs::remove_file(&path);
    Ok(())
}

/// The highest score in each recording, for trying the model on more voices.
pub fn scores(files: &[String]) -> Result<()> {
    let mut listener = Listener::new()?;
    for file in files {
        let bytes = std::fs::read(file).with_context(|| file.clone())?;
        let mut sound: Vec<i16> =
            bytes.get(44..).unwrap_or_default().as_chunks::<2>().0.iter().map(|b| i16::from_le_bytes(*b)).collect();
        sound.extend([0; STEP * 6]);
        // Two seconds of silence, as at the start.
        for _ in 0..25 {
            listener.score(&[0; STEP])?;
        }
        let mut best = 0f32;
        for step in sound.as_chunks::<STEP>().0 {
            best = best.max(listener.score(step)?);
        }
        println!("{best:.2} {file}");
    }
    Ok(())
}
