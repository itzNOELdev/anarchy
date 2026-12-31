//! Pictures as the camera gives them, and the cuts of them the models want.
//! Plain arithmetic, so it is tested without a camera or a model.

use anyhow::{Result, bail};

/// A picture in color, or with all three channels alike from an infrared camera.
#[derive(Clone)]
pub struct Picture {
    pub w: usize,
    pub h: usize,
    pub rgb: Vec<u8>,
}

pub type Point = [f32; 2];

/// A face the detector found: its box (x, y, width, height), how sure it is,
/// and the right eye, left eye, nose, right and left corner of the mouth.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Found {
    pub bounds: [f32; 4],
    pub sure: f32,
    pub marks: [Point; 5],
}

/// Where the five marks sit in the 112x112 cut the recognizer was taught on.
const RESTING: [Point; 5] =
    [[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366], [41.5493, 92.3655], [70.7299, 92.2041]];
pub const CUT: usize = 112;

impl Picture {
    pub fn new(w: usize, h: usize, rgb: Vec<u8>) -> Result<Self> {
        if w == 0 || h == 0 || w > 4096 || h > 4096 || rgb.len() != w * h * 3 {
            bail!("a picture of {w}x{h} with {} bytes", rgb.len());
        }
        Ok(Self { w, h, rgb })
    }

    pub fn from_grey(w: usize, h: usize, stride: usize, bytes: &[u8]) -> Result<Self> {
        Self::lines(w, h, stride, w, bytes, |line, out| {
            for (&v, p) in line.iter().zip(out.chunks_exact_mut(3)) {
                p.fill(v);
            }
        })
    }

    /// Ten to sixteen bits a pixel, as some infrared cameras send: stretched to
    /// what the frame really holds, since none of them says which it is.
    pub fn from_y16(w: usize, h: usize, stride: usize, bytes: &[u8]) -> Result<Self> {
        let top = bytes.chunks_exact(2).map(|p| u16::from_le_bytes([p[0], p[1]])).max().unwrap_or(0);
        let shift = (16 - top.leading_zeros()).saturating_sub(8);
        Self::lines(w, h, stride, w * 2, bytes, |line, out| {
            for (v, p) in line.chunks_exact(2).zip(out.chunks_exact_mut(3)) {
                p.fill((u16::from_le_bytes([v[0], v[1]]) >> shift) as u8);
            }
        })
    }

    pub fn from_yuyv(w: usize, h: usize, stride: usize, bytes: &[u8]) -> Result<Self> {
        Self::lines(w, h, stride, w * 2, bytes, |line, out| {
            for (v, p) in line.chunks_exact(4).zip(out.chunks_exact_mut(6)) {
                let (u, r) = (v[1] as f32 - 128.0, v[3] as f32 - 128.0);
                for (y, p) in [v[0], v[2]].into_iter().zip(p.chunks_exact_mut(3)) {
                    let y = 1.164 * (y as f32 - 16.0);
                    p[0] = (y + 1.596 * r) as u8;
                    p[1] = (y - 0.392 * u - 0.813 * r) as u8;
                    p[2] = (y + 2.017 * u) as u8;
                }
            }
        })
    }

    fn lines(
        w: usize,
        h: usize,
        stride: usize,
        need: usize,
        bytes: &[u8],
        each: impl Fn(&[u8], &mut [u8]),
    ) -> Result<Self> {
        let stride = stride.max(need);
        if w == 0 || h == 0 || w % 2 != 0 || bytes.len() < stride * (h - 1) + need {
            bail!("a short frame");
        }
        let mut rgb = vec![0; w * h * 3];
        for (line, out) in bytes.chunks(stride).zip(rgb.chunks_exact_mut(w * 3)) {
            each(&line[..need], out);
        }
        Self::new(w, h, rgb)
    }

    pub fn from_jpeg(bytes: &[u8]) -> Result<Self> {
        let mut jpeg = jpeg_decoder::Decoder::new(bytes);
        jpeg.set_max_decoding_buffer_size(4096 * 4096 * 3);
        let data = jpeg.decode()?;
        let info = jpeg.info().ok_or_else(|| anyhow::anyhow!("a picture without a size"))?;
        let (w, h) = (info.width as usize, info.height as usize);
        match info.pixel_format {
            jpeg_decoder::PixelFormat::RGB24 => Self::new(w, h, data),
            jpeg_decoder::PixelFormat::L8 => Self::new(w, h, data.into_iter().flat_map(|v| [v; 3]).collect()),
            _ => bail!("a picture in colors no camera sends"),
        }
    }

    /// How bright it is, 0 to 255, from every eighth pixel.
    pub fn light(&self) -> f32 {
        let every = self.rgb.chunks_exact(3).step_by(8);
        let count = every.len().max(1) as f32;
        every.map(|p| p[0] as f32 * 0.299 + p[1] as f32 * 0.587 + p[2] as f32 * 0.114).sum::<f32>() / count
    }

    /// The color between pixels, whose centers are at whole numbers; black outside.
    fn at(&self, x: f32, y: f32) -> [f32; 3] {
        let (x0, y0) = (x.floor(), y.floor());
        let (fx, fy) = (x - x0, y - y0);
        let mut out = [0.0; 3];
        for (dx, dy, part) in
            [(0, 0, (1.0 - fx) * (1.0 - fy)), (1, 0, fx * (1.0 - fy)), (0, 1, (1.0 - fx) * fy), (1, 1, fx * fy)]
        {
            let (px, py) = (x0 as i64 + dx, y0 as i64 + dy);
            if px < 0 || py < 0 || px >= self.w as i64 || py >= self.h as i64 {
                continue;
            }
            let i = (py as usize * self.w + px as usize) * 3;
            for c in 0..3 {
                out[c] += self.rgb[i + c] as f32 * part;
            }
        }
        out
    }

    /// `size`x`size` planes, one after another in the order `order` gives them,
    /// each pixel read from where `from` says it comes from.
    fn planes(&self, size: usize, order: [usize; 3], scale: f32, from: impl Fn(f32, f32) -> (f32, f32)) -> Vec<f32> {
        let n = size * size;
        let mut out = vec![0.0; n * 3];
        for y in 0..size {
            for x in 0..size {
                let (sx, sy) = from(x as f32, y as f32);
                let color = self.at(sx, sy);
                for (plane, &c) in order.iter().enumerate() {
                    out[plane * n + y * size + x] = color[c] * scale;
                }
            }
        }
        out
    }

    /// The whole picture in a square for the detector (blue first), and what
    /// its measures are multiplied by to be ours.
    pub fn whole(&self, size: usize) -> (Vec<f32>, f32) {
        let scale = self.w.max(self.h) as f32 / size as f32;
        (self.planes(size, [2, 1, 0], 1.0, |x, y| ((x + 0.5) * scale - 0.5, (y + 0.5) * scale - 0.5)), scale)
    }

    /// The face turned and scaled so its marks lie where the recognizer wants them.
    pub fn aligned(&self, face: &Found) -> Option<Vec<f32>> {
        let [a, b, tx, ty] = similarity(&face.marks)?;
        let det = a * a + b * b;
        if !det.is_finite() || det < 1e-8 {
            return None;
        }
        Some(self.planes(CUT, [0, 1, 2], 1.0, |u, v| {
            let (px, py) = (u - tx, v - ty);
            ((a * px + b * py) / det, (a * py - b * px) / det)
        }))
    }

    /// A square around the face for the photo check (blue first), kept inside the picture.
    pub fn around(&self, face: &Found, by: f32, size: usize) -> Vec<f32> {
        let [x, y, w, h] = face.bounds;
        let (fw, fh) = (self.w as f32, self.h as f32);
        let side = (w.max(h) * by).max(1.0).min(fw.min(fh));
        let left = (x + w / 2.0 - side / 2.0).clamp(0.0, fw - side);
        let top = (y + h / 2.0 - side / 2.0).clamp(0.0, fh - side);
        let step = side / size as f32;
        self.planes(size, [2, 1, 0], 1.0, |x, y| (left + (x + 0.5) * step - 0.5, top + (y + 0.5) * step - 0.5))
    }

    /// The upright square the face mesh wants, 0 to 1.
    pub fn upright(&self, face: &Found, size: usize) -> Vec<f32> {
        let [x, y, w, h] = face.bounds;
        let step = 1.5 * w.max(h) / size as f32;
        let (right, left) = (face.marks[0], face.marks[1]);
        let (sin, cos) = (left[1] - right[1]).atan2(left[0] - right[0]).sin_cos();
        let (cx, cy, half) = (x + w / 2.0, y + h / 2.0, size as f32 / 2.0);
        self.planes(size, [0, 1, 2], 1.0 / 255.0, |u, v| {
            let (dx, dy) = ((u + 0.5 - half) * step, (v + 0.5 - half) * step);
            (cx + cos * dx - sin * dy - 0.5, cy + sin * dx + cos * dy - 0.5)
        })
    }
}

/// The turn, size and shift that bring the marks nearest to `RESTING`:
/// `[a -b; b a]` and then the shift.
fn similarity(marks: &[Point; 5]) -> Option<[f32; 4]> {
    let middle = |points: &[Point; 5]| {
        let sum = points.iter().fold([0.0f64; 2], |s, p| [s[0] + p[0] as f64, s[1] + p[1] as f64]);
        [sum[0] / 5.0, sum[1] / 5.0]
    };
    let (from, to) = (middle(marks), middle(&RESTING));
    let (mut size, mut along, mut across) = (0.0, 0.0, 0.0);
    for (p, q) in marks.iter().zip(&RESTING) {
        let (px, py) = (p[0] as f64 - from[0], p[1] as f64 - from[1]);
        let (qx, qy) = (q[0] as f64 - to[0], q[1] as f64 - to[1]);
        size += px * px + py * py;
        along += px * qx + py * qy;
        across += px * qy - py * qx;
    }
    if !size.is_finite() || size <= f64::EPSILON {
        return None;
    }
    let (a, b) = (along / size, across / size);
    Some([a as f32, b as f32, (to[0] - a * from[0] + b * from[1]) as f32, (to[1] - b * from[0] - a * from[1]) as f32])
}

impl Found {
    /// How far the head is turned to the side, in distances between the eyes,
    /// and where the nose is between the eyes (0) and the mouth (1).
    pub fn pose(&self) -> [f32; 2] {
        let [r, l, n, a, b] = self.marks;
        let middle = [(r[0] + l[0]) / 2.0, (r[1] + l[1]) / 2.0];
        let apart = (l[0] - r[0]).hypot(l[1] - r[1]).max(1.0);
        let mouth = (a[1] + b[1]) / 2.0;
        [(n[0] - middle[0]) / apart, (n[1] - middle[1]) / (mouth - middle[1]).max(1.0)]
    }

    /// Whole in the picture, down to the mouth.
    pub fn whole_in(&self, w: usize, h: usize) -> bool {
        let [x, y, width, _] = self.bounds;
        let mouth = self.marks[3][1].max(self.marks[4][1]);
        x >= 8.0 && y >= 8.0 && x + width <= w as f32 - 8.0 && mouth <= h as f32 - 8.0
    }

    fn overlap(&self, other: &Found) -> f32 {
        let ([ax, ay, aw, ah], [bx, by, bw, bh]) = (self.bounds, other.bounds);
        let w = ((ax + aw).min(bx + bw) - ax.max(bx)).max(0.0);
        let h = ((ay + ah).min(by + bh) - ay.max(by)).max(0.0);
        w * h / (aw * ah + bw * bh - w * h).max(1.0)
    }
}

/// One face once, though the detector sees each several times; the largest first.
pub fn once(mut faces: Vec<Found>) -> Vec<Found> {
    faces.sort_by(|a, b| b.sure.total_cmp(&a.sure));
    let mut kept: Vec<Found> = Vec::new();
    for face in faces {
        if kept.iter().all(|k| k.overlap(&face) <= 0.3) {
            kept.push(face);
        }
    }
    kept.sort_by(|a, b| b.bounds[2].total_cmp(&a.bounds[2]));
    kept
}

#[cfg(test)]
mod tests {
    use super::*;

    fn found(x: f32, w: f32, sure: f32) -> Found {
        Found { bounds: [x, 100.0, w, w], sure, marks: RESTING }
    }

    #[test]
    fn a_face_already_where_it_should_be_is_not_moved() {
        let [a, b, tx, ty] = similarity(&RESTING).unwrap();
        assert!((a - 1.0).abs() < 1e-4 && b.abs() < 1e-4 && tx.abs() < 1e-2 && ty.abs() < 1e-2);
    }

    #[test]
    fn a_turned_large_and_moved_face_is_brought_back() {
        // The same marks, twice as large, turned by 30 degrees and elsewhere.
        let (sin, cos) = 30f32.to_radians().sin_cos();
        let marks = RESTING.map(|[x, y]| [2.0 * (cos * x - sin * y) + 200.0, 2.0 * (sin * x + cos * y) + 90.0]);
        let [a, b, tx, ty] = similarity(&marks).unwrap();
        for (m, r) in marks.iter().zip(&RESTING) {
            assert!((a * m[0] - b * m[1] + tx - r[0]).abs() < 0.01);
            assert!((b * m[0] + a * m[1] + ty - r[1]).abs() < 0.01);
        }
    }

    #[test]
    fn the_cut_reads_the_pixels_the_marks_are_on() {
        // A picture whose red says how far right and whose green how far down.
        let (w, h) = (256, 200);
        let rgb = (0..w * h).flat_map(|i| [(i % w) as u8, (i / w) as u8, 0]).collect();
        let picture = Picture::new(w, h, rgb).unwrap();
        let (sin, cos) = 0.2f32.sin_cos();
        let marks = RESTING.map(|[x, y]| [1.3 * (cos * x - sin * y) + 60.0, 1.3 * (sin * x + cos * y) + 20.0]);
        let cut = picture.aligned(&Found { marks, ..found(0.0, 50.0, 1.0) }).unwrap();
        let nose = 72 * CUT + 56;
        assert!((cut[nose] - marks[2][0]).abs() < 1.0, "{} is not {}", cut[nose], marks[2][0]);
        assert!((cut[CUT * CUT + nose] - marks[2][1]).abs() < 1.0);
    }

    #[test]
    fn marks_on_one_spot_give_no_cut() {
        let picture = Picture::new(4, 4, vec![9; 48]).unwrap();
        assert!(picture.aligned(&Found { marks: [[2.0, 2.0]; 5], ..found(0.0, 4.0, 1.0) }).is_none());
        assert!(picture.aligned(&Found { marks: [[f32::NAN, 2.0]; 5], ..found(0.0, 4.0, 1.0) }).is_none());
    }

    #[test]
    fn frames_come_out_in_their_colors() {
        let red = Picture::from_yuyv(2, 1, 4, &[81, 90, 81, 240]).unwrap();
        assert!(red.rgb[0] > 240 && red.rgb[1] < 15 && red.rgb[2] < 15, "{:?}", red.rgb);
        let grey = Picture::from_grey(2, 2, 3, &[1, 2, 99, 3, 4]).unwrap();
        assert_eq!(grey.rgb, [1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4]);
        // Ten bits: the brightest is white, not 3 of 255.
        let deep = Picture::from_y16(2, 1, 4, &[0xff, 0x03, 0x00, 0x02]).unwrap();
        assert_eq!((deep.rgb[0], deep.rgb[3]), (255, 128));
    }

    #[test]
    fn short_and_absurd_frames_are_refused() {
        assert!(Picture::from_yuyv(640, 480, 1280, &[0; 100]).is_err());
        assert!(Picture::from_grey(0, 0, 0, &[]).is_err());
        assert!(Picture::from_jpeg(b"\xff\xd8 not a picture").is_err());
        assert!(Picture::new(5000, 1, vec![0; 15000]).is_err());
    }

    #[test]
    fn one_face_counts_once_and_the_largest_is_first() {
        let faces = once(vec![found(10.0, 50.0, 0.7), found(12.0, 52.0, 0.9), found(200.0, 90.0, 0.8)]);
        assert_eq!(faces.iter().map(|f| f.bounds[2]).collect::<Vec<_>>(), [90.0, 52.0]);
    }

    #[test]
    fn a_turn_of_the_head_moves_the_pose() {
        let mut face = found(0.0, 80.0, 1.0);
        let [yaw, pitch] = face.pose();
        assert!(yaw.abs() < 0.05 && (0.3..0.7).contains(&pitch));
        face.marks[2][0] += 15.0;
        assert!(face.pose()[0] > 0.35);
    }
}
