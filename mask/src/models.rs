//! What the models say about a picture. All of them run on the ONNX runtime,
//! on the processor, and each file is checked against the sum it was tried with.

use crate::picture::{CUT, Found, Picture, once};
use anyhow::{Context, Result, bail};
use ort::environment::Environment;
use ort::session::Session;
use ort::session::builder::GraphOptimizationLevel;
use ort::value::Tensor;
use sha2::{Digest, Sha256};
use std::path::Path;

/// Each file, with its sum. `data/models` has the same list for the package.
pub const FILES: [(&str, &str); 5] = [
    ("face_detection_yunet_2023mar.onnx", "8f2383e4dd3cfbb4553ea8718107fc0423210dc964f9f4280604804ed2552fa4"),
    ("face_recognition_sface_2021dec.onnx", "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79"),
    ("face_landmarker_Nx3x256x256.onnx", "111795f8703cdeb6d0c68a9f3cc966a0f23f8786bb00f4577a11f461fc4276ac"),
    ("MiniFASNetV2.onnx", "b32929adc2d9c34b9486f8c4c7bc97c1b69bc0ea9befefc380e4faae4e463907"),
    ("MiniFASNetV1SE.onnx", "ebab7f90c7833fbccd46d3a555410e78d969db5438e169b6524be444862b3676"),
];
use crate::NUMBERS;

const WHOLE: usize = 640;
const MESH: usize = 256;
const LIVE: usize = 80;
/// How much of what is around the face each of the two photo checks sees.
const AROUND: [f32; 2] = [2.7, 4.0];
/// The mesh's points on the rim of each eye: one corner, two above, the other
/// corner, two below.
const EYES: [[usize; 6]; 2] = [[33, 160, 158, 133, 153, 144], [362, 385, 387, 263, 373, 380]];
const IRISES: [usize; 2] = [468, 473];

pub struct Models {
    detect: Session,
    recognize: Session,
    mesh: Session,
    live: Option<[Session; 2]>,
}

/// What the eyes do.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Eyes {
    /// How open the less open one is: its height over its width.
    pub open: f32,
    /// Where the irises are between the corners of the eyes, 0.5 the middle,
    /// and above (less than 0) or below the line between them.
    pub gaze: [f32; 2],
    /// How sure the mesh is that it sees a face.
    pub sure: f32,
}

impl Models {
    /// `color` is a webcam, whose pictures need the photo checks. No more
    /// than `threads` of the processor's are used.
    pub fn open(dir: &Path, color: bool, threads: usize) -> Result<Self> {
        let env = ort::init_from("libonnxruntime.so.1")
            .context("the ONNX runtime is missing")?
            .with_name("mask")
            .with_telemetry(false)
            .build()?;
        let load = |at: usize| -> Result<Session> {
            let (name, sum) = FILES[at];
            let bytes = std::fs::read(dir.join(name)).with_context(|| format!("no {name}"))?;
            if format!("{:x}", Sha256::digest(&bytes)) != sum {
                bail!("{name} is not the file it should be");
            }
            session(&env, &bytes, threads).with_context(|| name.to_string())
        };
        Ok(Self {
            detect: load(0)?,
            recognize: load(1)?,
            mesh: load(2)?,
            live: if color { Some([load(3)?, load(4)?]) } else { None },
        })
    }

    /// Every face, the largest first.
    pub fn faces(&mut self, picture: &Picture) -> Result<Vec<Found>> {
        let (input, scale) = picture.whole(WHOLE);
        let out =
            self.detect.run(ort::inputs![Tensor::from_array((vec![1i64, 3, WHOLE as i64, WHOLE as i64], input))?])?;
        let mut faces = Vec::new();
        for stride in [8usize, 16, 32] {
            let read = |name: &str, each: usize| -> Result<&[f32]> {
                let (_, data) = out
                    .get(format!("{name}_{stride}"))
                    .context("the detector lacks an output")?
                    .try_extract_tensor::<f32>()?;
                let cells = (WHOLE / stride).pow(2);
                if data.len() != cells * each {
                    bail!("the detector's {name} has {} numbers", data.len());
                }
                Ok(data)
            };
            decode(read("cls", 1)?, read("obj", 1)?, read("bbox", 4)?, read("kps", 10)?, stride, scale, &mut faces);
        }
        Ok(once(faces))
    }

    /// The face as numbers: near for one person, far for another.
    pub fn numbers(&mut self, picture: &Picture, face: &Found) -> Result<Vec<f32>> {
        let cut = picture.aligned(face).context("the marks are on one spot")?;
        let out =
            self.recognize.run(ort::inputs![Tensor::from_array((vec![1i64, 3, CUT as i64, CUT as i64], cut))?])?;
        let (_, data) = out[0].try_extract_tensor::<f32>()?;
        unit(data).context("the recognizer gave no numbers")
    }

    pub fn eyes(&mut self, picture: &Picture, face: &Found) -> Result<Eyes> {
        let input = picture.upright(face, MESH);
        let out = self.mesh.run(ort::inputs![Tensor::from_array((vec![1i64, 3, MESH as i64, MESH as i64], input))?])?;
        let (mut points, mut sure) = (None, 1.0);
        for (_, value) in out.iter() {
            let Ok((_, data)) = value.try_extract_tensor::<f32>() else { continue };
            match data.len() {
                1434 => points = Some(data.to_vec()),
                1 => sure = if (0.0..=1.0).contains(&data[0]) { data[0] } else { 1.0 / (1.0 + (-data[0]).exp()) },
                _ => {}
            }
        }
        read_eyes(&points.context("the mesh gave no points")?, sure).context("the mesh's points make no eyes")
    }

    /// How much the picture looks like a person in the room, and not like a
    /// photo or a screen, 0 to 1. An infrared camera has no such check.
    pub fn live(&mut self, picture: &Picture, face: &Found) -> Result<Option<f32>> {
        let Some(models) = &mut self.live else { return Ok(None) };
        let mut sum = 0.0;
        for (model, by) in models.iter_mut().zip(AROUND) {
            let input = picture.around(face, by, LIVE);
            let out = model.run(ort::inputs![Tensor::from_array((vec![1i64, 3, LIVE as i64, LIVE as i64], input))?])?;
            let (_, data) = out[0].try_extract_tensor::<f32>()?;
            sum += second_of_three(data).context("a photo check gave no answer")?;
        }
        Ok(Some(sum / 2.0))
    }
}

fn session(env: &Environment, bytes: &[u8], threads: usize) -> Result<Session> {
    let wrong = |e: ort::Error<ort::session::builder::SessionBuilder>| anyhow::anyhow!("{e}");
    Ok(Session::builder(env)?
        .with_optimization_level(GraphOptimizationLevel::Level3)
        .map_err(wrong)?
        .with_intra_threads(threads)
        .map_err(wrong)?
        // Threads that wait by spinning keep the processor busy between frames.
        .with_intra_op_spinning(false)
        .map_err(wrong)?
        .commit_from_memory(bytes)?)
}

/// The detector's grid: how sure each cell is, the distances from the cell to
/// the face's edges and to its marks, in cells.
fn decode(
    class: &[f32],
    object: &[f32],
    bounds: &[f32],
    marks: &[f32],
    stride: usize,
    scale: f32,
    faces: &mut Vec<Found>,
) {
    let across = WHOLE / stride;
    let step = stride as f32 * scale;
    for cell in 0..class.len() {
        let sure = (class[cell].clamp(0.0, 1.0) * object[cell].clamp(0.0, 1.0)).sqrt();
        if !(sure >= 0.6) {
            continue;
        }
        let (x, y) = ((cell % across) as f32, (cell / across) as f32);
        let b = &bounds[cell * 4..][..4];
        let (w, h) = (b[2].exp() * step, b[3].exp() * step);
        let (cx, cy) = ((x + b[0]) * step, (y + b[1]) * step);
        let m = &marks[cell * 10..][..10];
        let face = Found {
            bounds: [cx - w / 2.0, cy - h / 2.0, w, h],
            sure,
            marks: std::array::from_fn(|i| [(x + m[i * 2]) * step, (y + m[i * 2 + 1]) * step]),
        };
        let fine = face.bounds.iter().chain(face.marks.iter().flatten()).all(|v| v.is_finite());
        if fine && w >= 12.0 && h >= 12.0 {
            faces.push(face);
        }
    }
}

fn read_eyes(points: &[f32], sure: f32) -> Option<Eyes> {
    let far = points.iter().fold(0f32, |m, v| m.max(v.abs()));
    if !sure.is_finite() || points.iter().any(|v| !v.is_finite()) {
        return None;
    }
    let at = |i: usize| [points[i * 3], points[i * 3 + 1]];
    let apart = |a: [f32; 2], b: [f32; 2]| (a[0] - b[0]).hypot(a[1] - b[1]);
    let (mut open, mut gaze) = (f32::MAX, [0.0; 2]);
    for (eye, iris) in EYES.iter().zip(IRISES) {
        let p = eye.map(at);
        let wide = apart(p[0], p[3]);
        if wide <= far * 1e-3 {
            return None;
        }
        open = open.min((apart(p[1], p[5]) + apart(p[2], p[4])) / (2.0 * wide));
        let i = at(iris);
        let along = [(p[3][0] - p[0][0]) / wide, (p[3][1] - p[0][1]) / wide];
        let d = [i[0] - p[0][0], i[1] - p[0][1]];
        gaze[0] += (d[0] * along[0] + d[1] * along[1]) / wide / 2.0;
        gaze[1] += (d[1] * along[0] - d[0] * along[1]) / wide / 2.0;
    }
    Some(Eyes { open, gaze, sure })
}

/// Made one long, so that comparing is a sum of products.
fn unit(data: &[f32]) -> Option<Vec<f32>> {
    let long = data.iter().map(|&v| v as f64 * v as f64).sum::<f64>().sqrt();
    (data.len() == NUMBERS && long.is_finite() && long > 1e-6)
        .then(|| data.iter().map(|&v| (v as f64 / long) as f32).collect())
}

fn second_of_three(data: &[f32]) -> Option<f32> {
    if data.len() != 3 || data.iter().any(|v| !v.is_finite()) {
        return None;
    }
    let top = data.iter().copied().fold(f32::MIN, f32::max);
    Some((data[1] - top).exp() / data.iter().map(|v| (v - top).exp()).sum::<f32>())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_cell_becomes_the_face_it_stands_for() {
        let cells = (WHOLE / 32usize).pow(2);
        let (mut class, mut object) = (vec![0.0; cells], vec![1.0; cells]);
        let (mut bounds, marks) = (vec![0.0; cells * 4], vec![0.5; cells * 10]);
        class[45] = 0.81; // The sixth cell of the third row.
        bounds[45 * 4..][..4].copy_from_slice(&[0.5, 0.5, 2f32.ln(), 3f32.ln()]);
        class[7] = f32::NAN;
        object[9] = f32::INFINITY;
        let mut faces = Vec::new();
        decode(&class, &object, &bounds, &marks, 32, 2.0, &mut faces);
        assert_eq!(faces.len(), 1);
        let face = faces[0];
        assert!((face.sure - 0.9).abs() < 1e-5);
        assert_eq!(face.marks[0], [5.5 * 64.0, 2.5 * 64.0]);
        assert!((face.bounds[2] - 128.0).abs() < 0.01 && (face.bounds[3] - 192.0).abs() < 0.01);
    }

    fn mesh(height: f32, iris: f32) -> Vec<f32> {
        let mut points = vec![0.0; 1434];
        for (n, (eye, at)) in EYES.iter().zip(IRISES).enumerate() {
            let x = 60.0 + 80.0 * n as f32;
            for (i, (dx, dy)) in eye.iter().zip([
                (0.0, 0.0),
                (12.0, -height),
                (28.0, -height),
                (40.0, 0.0),
                (28.0, height),
                (12.0, height),
            ]) {
                points[i * 3] = x + dx;
                points[i * 3 + 1] = 100.0 + dy;
            }
            points[at * 3] = x + 40.0 * iris;
            points[at * 3 + 1] = 100.0;
        }
        points
    }

    #[test]
    fn eyes_open_close_and_look_aside() {
        let open = read_eyes(&mesh(6.0, 0.5), 1.0).unwrap();
        assert!((open.open - 0.3).abs() < 1e-4 && (open.gaze[0] - 0.5).abs() < 1e-4 && open.gaze[1].abs() < 1e-4);
        assert!(read_eyes(&mesh(1.0, 0.5), 1.0).unwrap().open < 0.06);
        assert!((read_eyes(&mesh(6.0, 0.8), 1.0).unwrap().gaze[0] - 0.8).abs() < 1e-4);
        // One eye shut is not both open.
        let mut wink = mesh(6.0, 0.5);
        for i in [160, 158, 153, 144] {
            wink[i * 3 + 1] = 100.0;
        }
        assert!(read_eyes(&wink, 1.0).unwrap().open < 0.01);
        assert!(read_eyes(&vec![0.0; 1434], 1.0).is_none());
        assert!(read_eyes(&vec![f32::NAN; 1434], 1.0).is_none());
    }

    #[test]
    fn broken_answers_are_no_answers() {
        assert!(unit(&[0.0; NUMBERS]).is_none() && unit(&[f32::NAN; NUMBERS]).is_none() && unit(&[1.0; 5]).is_none());
        assert!((unit(&[2.0; NUMBERS]).unwrap().iter().map(|v| v * v).sum::<f32>() - 1.0).abs() < 1e-4);
        assert!(second_of_three(&[1.0, 2.0]).is_none() && second_of_three(&[1.0, f32::NAN, 0.0]).is_none());
        assert!(second_of_three(&[-9.0, 9.0, -9.0]).unwrap() > 0.99);
    }
}
