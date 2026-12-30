//! Random things that are the same every time, for the tests. `BACKSTAGE_SEEDS=20` makes
//! twenty times as many.

use serde_json::{Value, json};

/// Small, and the same every time for the same seed.
pub struct Dice(pub u64);

impl Dice {
    /// What was right once, with pieces cut out, repeated, swapped and written over.
    pub fn mangled(&mut self, text: &str) -> String {
        let mut out = text.as_bytes().to_vec();
        for _ in 0..self.roll(9) {
            let from = self.roll(out.len() + 1);
            let to = (from + self.roll(24)).min(out.len());
            match self.roll(5) {
                0 => drop(out.drain(from..to)),
                1 => {
                    let piece = out[from..to].to_vec();
                    let at = self.roll(out.len() + 1);
                    out.splice(at..at, piece);
                }
                2 => out[from..to].fill(*self.one(b" \n():/.-0*[\"\\=")),
                3 => out[from..to].iter_mut().for_each(|byte| *byte = self.roll(256) as u8),
                _ => out.truncate(self.roll(out.len() + 1)),
            }
        }
        String::from_utf8_lossy(&out).into_owned()
    }

    pub fn roll(&mut self, sides: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 11) as usize % sides
    }

    pub fn one<'a, T>(&mut self, of: &'a [T]) -> &'a T {
        &of[self.roll(of.len())]
    }

    pub fn json(&mut self, depth: usize) -> Value {
        const TEXTS: [&str; 14] = [
            "",
            "x",
            "on",
            "true",
            "slow-pause",
            "special:magic",
            "0-7",
            "steam",
            "*",
            "\0\u{1b}[2J",
            "9999999999999999999999",
            "2G",
            "-1",
            "é#@",
        ];
        const NAMES: [&str; 24] = [
            "on",
            "plugged",
            "battery",
            "pauseAfter",
            "learn",
            "away",
            "cores",
            "parked",
            "apps",
            "full",
            "messengers",
            "hidden",
            "name",
            "address",
            "class",
            "pid",
            "workspace",
            "mapped",
            "pinned",
            "activeWorkspace",
            "specialWorkspace",
            "dpmsStatus",
            "memory",
            "processor",
        ];
        match self.roll(if depth > 3 { 8 } else { 12 }) {
            0 => Value::Null,
            1 => json!(true),
            2 => json!(false),
            3 => json!(self.roll(5) as i64 - 2),
            4 => json!(1e300),
            5 => json!(u64::MAX),
            6 | 7 => json!(self.one(&TEXTS)),
            8 | 9 => (0..self.roll(6)).map(|_| self.json(depth + 1)).collect(),
            _ => Value::Object(
                (0..self.roll(8)).map(|_| ((*self.one(&NAMES)).to_owned(), self.json(depth + 1))).collect(),
            ),
        }
    }
}

pub fn seeds(of: u64) -> impl Iterator<Item = Dice> {
    let times = std::env::var("BACKSTAGE_SEEDS").ok().and_then(|text| text.parse().ok()).unwrap_or(1);
    (1..=of * times).map(|seed| Dice(seed.wrapping_mul(0x9e37_79b9_7f4a_7c15) | 1))
}
