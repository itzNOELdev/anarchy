//! What the scanner says of one frame. It is all that ever leaves the scanner:
//! no picture does, and nothing of who is stored goes in.

use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Seen {
    /// Milliseconds since the camera was started.
    pub at: u64,
    /// How bright the picture is, 0 to 255.
    pub light: f32,
    pub faces: usize,
    pub face: Option<Face>,
}

/// The largest face, measured in widths of the picture.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
pub struct Face {
    /// Its middle, 0 to 1.
    pub at: [f32; 2],
    pub width: f32,
    pub whole: bool,
    pub pose: [f32; 2],
    pub numbers: Vec<f32>,
    /// None from an infrared camera.
    pub live: Option<f32>,
    /// None when the eyes can't be made out.
    pub open: Option<f32>,
    pub gaze: [f32; 2],
}

impl Seen {
    /// Whether every number is one, and in reason: the scanner is not trusted
    /// to be well, only to be separate.
    pub fn sane(&self) -> bool {
        let Some(f) = &self.face else { return self.light.is_finite() };
        let long: f32 = f.numbers.iter().map(|v| v * v).sum();
        let small = |v: &f32| v.is_finite() && v.abs() < 100.0;
        self.light.is_finite()
            && self.faces > 0
            && f.numbers.len() == crate::NUMBERS
            && (0.98..1.02).contains(&long)
            && f.at.iter().chain(&f.pose).chain(&f.gaze).chain([&f.width]).chain(&f.live).chain(&f.open).all(small)
    }
}

/// How alike two faces are, 1 the same picture.
pub fn alike(a: &[f32], b: &[f32]) -> f32 {
    if a.len() != b.len() { -1.0 } else { a.iter().zip(b).map(|(a, b)| a * b).sum() }
}

#[cfg(test)]
pub mod made {
    //! Faces for tests: a direction for each person, and a little noise.
    use super::*;

    pub fn person(who: usize, noise: usize, much: f32) -> Vec<f32> {
        let mut v = vec![0.0; crate::NUMBERS];
        v[who % 60] = 1.0;
        v[60 + noise % 60] = much;
        let long = v.iter().map(|x| x * x).sum::<f32>().sqrt();
        v.iter_mut().for_each(|x| *x /= long);
        v
    }

    pub fn seen(at: u64, who: usize) -> Seen {
        let face = Face {
            at: [0.5, 0.5],
            width: 0.25,
            whole: true,
            pose: [0.0, 0.5],
            numbers: person(who, at as usize / 33, 0.3),
            live: Some(0.98),
            open: Some(0.3),
            gaze: [0.5, 0.0],
        };
        Seen { at, light: 90.0, faces: 1, face: Some(face) }
    }

    #[test]
    fn nonsense_is_noticed() {
        assert!(seen(0, 1).sane() && Seen::default().sane());
        let with = |f: &dyn Fn(&mut Face)| {
            let mut s = seen(0, 1);
            f(s.face.as_mut().unwrap());
            s.sane()
        };
        assert!(!with(&|f| f.numbers = vec![]));
        assert!(!with(&|f| f.numbers.iter_mut().for_each(|v| *v *= 100.0)));
        assert!(!with(&|f| f.live = Some(f32::NAN)));
        assert!(!with(&|f| f.width = f32::INFINITY));
        assert!(!Seen { faces: 0, ..seen(0, 1) }.sane());
    }
}
