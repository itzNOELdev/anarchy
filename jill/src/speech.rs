//! Turns text into sound with Supertonic 3, in a process of its own that is
//! gone when Jill has been quiet for a while, and its half a gigabyte with it.
//!
//! Reads one sentence to a line, and writes each back as a count of samples and
//! then the samples, 16 bit at `RATE`. How the four models are chained follows
//! Supertone's own example (MIT).

use anyhow::{Context, Result, anyhow};
use ort::environment::Environment;
use ort::session::builder::SessionBuilder;
use ort::session::{Session, SessionInputValue};
use ort::value::Tensor;
use serde_json::Value;
use std::borrow::Cow;
use std::io::{BufRead, Write};
use std::path::Path;
use unicode_normalization::UnicodeNormalization;

pub const RATE: usize = 44_100;
/// Each step cleans the sound up a little more. Eight is what the makers use.
const STEPS: usize = 8;
const SPEED: f32 = 1.05;
/// Samples in one step of the model's own sound, and numbers that describe it.
const CHUNK: usize = 512 * 6;
const WIDTH: usize = 24 * 6;

type Part = (Vec<i64>, Vec<f32>);

struct Speech {
    length: Session,
    words: Session,
    sound: Session,
    wave: Session,
    letters: Vec<i64>,
    /// How the chosen voice sounds, and how it times its words.
    style: Part,
    pace: Part,
}

pub fn run(folder: &Path, voice: &str) -> Result<()> {
    let mut speech = Speech::open(folder, voice)?;
    let (input, mut out) = (std::io::stdin().lock(), std::io::stdout().lock());
    for line in input.lines() {
        let sound = speech.say(&line?)?;
        out.write_all(&(sound.len() as u32).to_le_bytes())?;
        out.write_all(&sound.iter().flat_map(|s| s.to_le_bytes()).collect::<Vec<_>>())?;
        out.flush()?;
    }
    Ok(())
}

pub fn wrong<E: std::fmt::Display>(error: E) -> anyhow::Error {
    anyhow!("{error}")
}

pub struct Engine(Environment);

/// The system's ONNX Runtime, which her listening uses too.
pub fn engine() -> Result<Engine> {
    let env = ort::init_from("libonnxruntime.so.1").map_err(wrong)?.with_telemetry(false).build().map_err(wrong)?;
    Ok(Engine(env))
}

impl Engine {
    pub fn builder(&self, threads: usize) -> Result<SessionBuilder> {
        Session::builder(&self.0)
            .map_err(wrong)?
            .with_intra_threads(threads)
            .map_err(wrong)?
            // Threads that spin while they wait keep the sound itself waiting.
            .with_intra_op_spinning(false)
            .map_err(wrong)
    }
}

fn tensor(part: &Part) -> Result<SessionInputValue<'static>> {
    Ok(Tensor::from_array((part.0.clone(), part.1.clone())).map_err(wrong)?.into())
}

fn infer(session: &mut Session, inputs: Vec<(&'static str, SessionInputValue<'static>)>) -> Result<Part> {
    let inputs: Vec<(Cow<'static, str>, _)> = inputs.into_iter().map(|(name, value)| (name.into(), value)).collect();
    let out = session.run(inputs).map_err(wrong)?;
    let (shape, data) = out[0].try_extract_tensor::<f32>().map_err(wrong)?;
    Ok((shape.to_vec(), data.to_vec()))
}

fn json(path: &Path) -> Result<Value> {
    let text = std::fs::read_to_string(path).with_context(|| path.display().to_string())?;
    Ok(serde_json::from_str(&text)?)
}

fn part(style: &Value) -> Result<Part> {
    fn flat(value: &Value, into: &mut Vec<f32>) {
        match value {
            Value::Array(all) => all.iter().for_each(|v| flat(v, into)),
            other => into.push(other.as_f64().unwrap_or(0.0) as f32),
        }
    }
    let mut data = vec![];
    flat(&style["data"], &mut data);
    let shape = style["dims"].as_array().context("not a voice")?.iter().filter_map(Value::as_i64).collect();
    Ok((shape, data))
}

impl Speech {
    fn open(folder: &Path, voice: &str) -> Result<Self> {
        let engine = engine()?;
        let threads = std::thread::available_parallelism().map_or(4, |n| n.get() / 2).clamp(1, 4);
        let model = |name: &str| -> Result<Session> {
            engine.builder(threads)?.commit_from_file(folder.join("onnx").join(name)).map_err(wrong)
        };
        let style = json(&folder.join("voice_styles").join(format!("{voice}.json")))?;
        let letters = json(&folder.join("onnx/unicode_indexer.json"))?;
        Ok(Self {
            length: model("duration_predictor.onnx")?,
            words: model("text_encoder.onnx")?,
            sound: model("vector_estimator.onnx")?,
            wave: model("vocoder.onnx")?,
            letters: letters.as_array().context("no letters")?.iter().map(|v| v.as_i64().unwrap_or(-1)).collect(),
            style: part(&style["style_ttl"])?,
            pace: part(&style["style_dp"])?,
        })
    }

    fn say(&mut self, text: &str) -> Result<Vec<i16>> {
        let ids: Vec<i64> = format!("<en>{}</en>", text.trim())
            .nfkd()
            .filter_map(|c| self.letters.get(c as usize).copied())
            .filter(|id| *id >= 0)
            .collect();
        let count = ids.len();
        let ids = || -> Result<SessionInputValue<'static>> {
            Ok(Tensor::from_array((vec![1, count as i64], ids.clone())).map_err(wrong)?.into())
        };
        let mask = (vec![1, 1, count as i64], vec![1.0; count]);

        let seconds = infer(
            &mut self.length,
            vec![("text_ids", ids()?), ("style_dp", tensor(&self.pace)?), ("text_mask", tensor(&mask)?)],
        )?;
        // Longer than any one sentence, should the model ever lose count.
        let seconds = (seconds.1.first().copied().unwrap_or(0.0) / SPEED).clamp(0.1, 40.0);
        let words = infer(
            &mut self.words,
            vec![("text_ids", ids()?), ("style_ttl", tensor(&self.style)?), ("text_mask", tensor(&mask)?)],
        )?;

        let samples = (seconds * RATE as f32) as usize;
        let steps = samples.div_ceil(CHUNK);
        let mut sound: Part = (vec![1, WIDTH as i64, steps as i64], noise(WIDTH * steps));
        let whole = (vec![1, 1, steps as i64], vec![1.0; steps]);
        for step in 0..STEPS {
            sound = infer(
                &mut self.sound,
                vec![
                    ("noisy_latent", tensor(&sound)?),
                    ("text_emb", tensor(&words)?),
                    ("style_ttl", tensor(&self.style)?),
                    ("text_mask", tensor(&mask)?),
                    ("latent_mask", tensor(&whole)?),
                    ("current_step", tensor(&(vec![1], vec![step as f32]))?),
                    ("total_step", tensor(&(vec![1], vec![STEPS as f32]))?),
                ],
            )?;
        }
        let wave = infer(&mut self.wave, vec![("latent", tensor(&sound)?)])?.1;
        Ok(wave.iter().take(samples).map(|s| (s.clamp(-1.0, 1.0) * 32767.0) as i16).collect())
    }
}

/// Evenly spread noise, the same every time, so a sentence always sounds alike.
fn noise(count: usize) -> Vec<f32> {
    let mut seed = 0x9e37_79b9_7f4a_7c15u64;
    let mut next = || {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        ((seed >> 11) as f64 / (1u64 << 53) as f64).max(1e-12)
    };
    (0..count).map(|_| ((-2.0 * next().ln()).sqrt() * (std::f64::consts::TAU * next()).cos()) as f32).collect()
}
