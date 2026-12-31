//! A logo drawn from a picture instead of from text.
//!
//! dook moves cells about and never looks at what is in them, so the picture is cut into tiles the
//! size of a cell, and each tile gets a character of its own from Unicode's private planes. The
//! effects see text; `raster` draws the tile a character stands for.

use std::{
    fs::File,
    io::{BufRead, BufReader, Cursor, Seek},
    path::Path,
};

use anyhow::{Context, Result, bail};

/// The first tile's character. This plane holds 65,534 of them, far more than a screen has cells.
const FIRST: u32 = 0x10_0000;
const TILES: u32 = 0xFFFE;

/// How much of the screen the picture may take, in percent.
const WIDTH: i64 = 50;
const HEIGHT: i64 = 50;

/// A shape, as how much of each pixel it covers.
#[derive(Clone, Debug, Eq, PartialEq)]
pub struct Picture {
    width: usize,
    height: usize,
    coverage: Vec<u8>,
}

/// Where a picture's tiles go on a screen of cells.
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub struct Layout {
    pub cols: i32,
    pub rows: i32,
}

impl Picture {
    /// The REYNARD lettering, made from `reynard/logo.svg`.
    pub fn reynard() -> Self {
        Self::decode(Cursor::new(include_bytes!("../assets/logo.png")))
            .expect("the bundled logo is a valid picture")
    }

    pub fn open(path: &Path) -> Result<Self> {
        let file = File::open(path).with_context(|| format!("cannot read {}", path.display()))?;
        Self::decode(BufReader::new(file))
            .with_context(|| format!("cannot draw {}", path.display()))
    }

    fn decode(data: impl BufRead + Seek) -> Result<Self> {
        let mut decoder = png::Decoder::new(data);
        decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);
        let mut reader = decoder.read_info()?;
        let mut pixels = vec![0; reader.output_buffer_size().context("too large")?];
        let info = reader.next_frame(&mut pixels)?;
        let samples = info.color_type.samples();
        // The last sample is the opacity, or the brightness of a picture that has none.
        let coverage: Vec<u8> = pixels[..info.buffer_size()]
            .chunks_exact(samples)
            .map(|pixel| pixel[samples - 1])
            .collect();
        let (width, height) = (info.width as usize, info.height as usize);
        if coverage.len() != width * height || coverage.iter().all(|covered| *covered == 0) {
            bail!("the picture is empty");
        }
        Ok(Self {
            width,
            height,
            coverage,
        })
    }

    /// The tiles that show the whole picture in its own shape, on a screen of this many cells.
    pub fn layout(&self, cols: i32, rows: i32, cell: (i32, i32)) -> Layout {
        let (width, height) = (self.width as i64, self.height as i64);
        let (cell_width, cell_height) = (i64::from(cell.0.max(1)), i64::from(cell.1.max(1)));
        let by_width = i64::from(cols) * WIDTH / 100;
        let by_height =
            i64::from(rows) * HEIGHT / 100 * cell_height * width / (height * cell_width);
        let tiles = by_width.min(by_height).max(1);
        let lines = (tiles * cell_width * height + width * cell_height - 1) / (width * cell_height);
        Layout {
            cols: tiles as i32,
            rows: lines.max(1) as i32,
        }
    }

    /// The text that stands for the picture: a character for every tile that shows any of it.
    pub fn text(&self, cols: i32, rows: i32, cell: (i32, i32)) -> String {
        let layout = self.layout(cols, rows, cell);
        let mut text = String::new();
        for row in 0..layout.rows {
            for col in 0..layout.cols {
                let index = (row * layout.cols + col) as u32;
                let seen = index < TILES
                    && self
                        .tile(layout, index, cell)
                        .iter()
                        .any(|covered| *covered > 0);
                text.push(if seen {
                    char::from_u32(FIRST + index).unwrap_or(' ')
                } else {
                    ' '
                });
            }
            text.push('\n');
        }
        text
    }

    /// How much of each pixel of a tile is covered, for tiles this many pixels wide and high.
    pub fn tile(&self, layout: Layout, index: u32, cell: (i32, i32)) -> Vec<u8> {
        let (cell_width, cell_height) = (cell.0 as usize, cell.1 as usize);
        let col = index as usize % layout.cols as usize;
        let row = index as usize / layout.cols as usize;
        // The picture is as wide as its tiles, and in the middle of their height.
        let step = self.width as f32 / (layout.cols as usize * cell_width) as f32;
        let above = ((layout.rows as usize * cell_height) as f32 - self.height as f32 / step) / 2.0;
        let samples = (step.ceil() as usize).clamp(2, 8);
        let mut out = Vec::with_capacity(cell_width * cell_height);
        for y in 0..cell_height {
            for x in 0..cell_width {
                let mut sum = 0.0;
                for sample in 0..samples * samples {
                    let part = |n: usize| (n as f32 + 0.5) / samples as f32;
                    let at_x = ((col * cell_width + x) as f32 + part(sample % samples)) * step;
                    let at_y =
                        ((row * cell_height + y) as f32 + part(sample / samples) - above) * step;
                    sum += self.at(at_x - 0.5, at_y - 0.5);
                }
                out.push((sum / (samples * samples) as f32).round() as u8);
            }
        }
        out
    }

    /// The coverage between the four nearest pixels, and none outside the picture.
    fn at(&self, x: f32, y: f32) -> f32 {
        if x < -0.5 || y < -0.5 || x > self.width as f32 - 0.5 || y > self.height as f32 - 0.5 {
            return 0.0;
        }
        let (x, y) = (x.max(0.0), y.max(0.0));
        let (x0, y0) = (x as usize, y as usize);
        let (x1, y1) = ((x0 + 1).min(self.width - 1), (y0 + 1).min(self.height - 1));
        let (right, below) = (x - x0 as f32, y - y0 as f32);
        let pixel = |x: usize, y: usize| f32::from(self.coverage[y * self.width + x]);
        let top = pixel(x0, y0) * (1.0 - right) + pixel(x1, y0) * right;
        let bottom = pixel(x0, y1) * (1.0 - right) + pixel(x1, y1) * right;
        top * (1.0 - below) + bottom * below
    }
}

/// The tile a character stands for.
pub fn tile_index(ch: char) -> Option<u32> {
    (u32::from(ch))
        .checked_sub(FIRST)
        .filter(|index| *index < TILES)
}

#[cfg(test)]
mod tests {
    use super::*;

    const CELL: (i32, i32) = (14, 32);

    #[test]
    fn the_logo_keeps_its_shape_and_fits_any_screen() {
        let picture = Picture::reynard();
        for (cols, rows) in [(182, 45), (240, 30), (60, 60), (20, 5), (1, 1)] {
            let layout = picture.layout(cols, rows, CELL);
            assert!(
                layout.cols <= cols && layout.rows <= rows,
                "{cols}x{rows}: {layout:?}"
            );
            let text = picture.text(cols, rows, CELL);
            assert_eq!(text.lines().count(), layout.rows as usize);
        }
        // Edge to edge: something in the first and in the last column.
        let layout = picture.layout(182, 45, CELL);
        let text = picture.text(182, 45, CELL);
        let last = layout.cols as usize - 1;
        for col in [0, last] {
            assert!(text.lines().any(|line| line.chars().nth(col) != Some(' ')));
        }
    }

    #[test]
    fn tiles_put_together_are_the_picture() {
        // Left half covered, right half not.
        let picture = Picture {
            width: 8,
            height: 4,
            coverage: [255, 255, 255, 255, 0, 0, 0, 0].repeat(4),
        };
        let layout = Layout { cols: 2, rows: 1 };
        let row = |index| picture.tile(layout, index, (4, 4))[..4].to_vec();
        // Soft only where the edge itself is.
        assert_eq!(row(0)[..3], [255; 3]);
        assert_eq!(row(1)[1..], [0; 3]);
        assert!(row(0)[3] > 128 && row(1)[0] < 128);
    }
}
