use regex::Regex;
use std::sync::LazyLock;
const SIZE_PAT: &str = r"([\d.,]+)\s(bytes|[kKMGT]?B)";

static ESCAPE_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"\x1b(?:\[[0-9;?]*[A-Za-z]|\][^\x07\x1b]*(?:\x07|\x1b\\)|[@-Z\\-_])").unwrap()
});
static PLAN_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(&format!(r"^\s*\d+\.\s.*\s{SIZE_PAT}\s*$")).unwrap());
static FLATPAK_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(&format!(
        r"^\S.*?(?:\s(\d+)/(\d+))?\u{{2026}}\s.*?(\d+)%(?:\s+{SIZE_PAT}/s)?(?:\s+[\d:]+)?\s*$"
    ))
    .unwrap()
});
static MISE_COUNT_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^mise\s[\u{2588}\u{2591}\s]*(\d+)/(\d+)\s·").unwrap());
static MISE_DOWNLOAD_RE: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(&format!(
        r"^\s+\S+@\S+\s.*\s([\d.]+)/{SIZE_PAT}(?:\s·\s{SIZE_PAT}/s)?\s*$"
    ))
    .unwrap()
});
static CURL_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^[#\s]*\s(\d+)(?:\.\d+)?%\s*$").unwrap());
fn unit_mult(unit: &str) -> f64 {
    match unit {
        "bytes" | "B" => 1.0,
        "kB" | "KB" => 1e3,
        "MB" => 1e6,
        "GB" => 1e9,
        "TB" => 1e12,
        _ => 1.0,
    }
}

fn in_bytes(number: &str, unit: &str) -> f64 {
    number
        .replace(',', ".")
        .parse::<f64>()
        .map(|n| n * unit_mult(unit))
        .unwrap_or(0.0)
}

pub fn shown_size(size: f64) -> (String, &'static str) {
    let (value, unit) = if size >= 1e9 {
        (size / 1e9, "GB")
    } else {
        (size / 1e6, "MB")
    };
    let num = if value >= 10.0 {
        format!("{value:.0}")
    } else {
        format!("{:.1}", value.max(0.1))
    };
    (num, unit)
}

pub fn shown_speed(rate: f64) -> String {
    if rate >= 1e6 {
        format!("{:.0}", rate / 1e6)
    } else {
        format!("0.{}", ((rate / 1e5) as i64).max(1))
    }
}

pub struct Progress {
    pub fraction: f64,
    pub rate: f64,
    pub total: f64,
    pub downloading: bool,
    pub tools: (usize, usize),
}

impl Default for Progress {
    fn default() -> Self {
        Self {
            fraction: 0.0,
            rate: 0.0,
            total: 0.0,
            downloading: false,
            tools: (0, 1),
        }
    }
}

impl Progress {
    pub fn feed(&mut self, line: &str) -> bool {
        if let Some(caps) = FLATPAK_RE.captures(line) {
            let step = caps
                .get(1)
                .and_then(|m| m.as_str().parse::<usize>().ok())
                .unwrap_or(1);
            let steps = caps
                .get(2)
                .and_then(|m| m.as_str().parse::<usize>().ok())
                .unwrap_or(1)
                .max(1);
            let pct = caps
                .get(3)
                .and_then(|m| m.as_str().parse::<f64>().ok())
                .unwrap_or(0.0);
            let rate = caps.get(4).map(|m| m.as_str());
            let unit = caps.get(5).map(|m| m.as_str());
            self.advance(
                ((step.saturating_sub(1)) as f64 + pct / 100.0) / steps as f64,
                rate,
                unit,
            );
            true
        } else if let Some(caps) = MISE_COUNT_RE.captures(line) {
            let done = caps
                .get(1)
                .and_then(|m| m.as_str().parse::<usize>().ok())
                .unwrap_or(0);
            let total = caps
                .get(2)
                .and_then(|m| m.as_str().parse::<usize>().ok())
                .unwrap_or(1)
                .max(1);
            self.tools = (done, total);
            true
        } else if let Some(caps) = MISE_DOWNLOAD_RE.captures(line) {
            let cur_str = caps.get(1).map(|m| m.as_str()).unwrap_or("0");
            let tot_str = caps.get(2).map(|m| m.as_str()).unwrap_or("0");
            let tot_unit = caps.get(3).map(|m| m.as_str()).unwrap_or("B");
            let total = in_bytes(tot_str, tot_unit);
            self.total = total;
            let (done, tools) = self.tools;
            if total > 0.0 {
                let part = (in_bytes(cur_str, tot_unit) / total).min(1.0);
                let rate = caps.get(4).map(|m| m.as_str());
                let unit = caps.get(5).map(|m| m.as_str());
                self.advance(
                    ((done as f64 + part).min(tools as f64)) / tools as f64,
                    rate,
                    unit,
                );
            }
            true
        } else if let Some(caps) = CURL_RE.captures(line) {
            let pct = caps
                .get(1)
                .and_then(|m| m.as_str().parse::<f64>().ok())
                .unwrap_or(0.0);
            self.advance(pct / 100.0, None, None);
            true
        } else {
            if let Some(caps) = PLAN_RE.captures(line) {
                let num = caps.get(1).map(|m| m.as_str()).unwrap_or("0");
                let unit = caps.get(2).map(|m| m.as_str()).unwrap_or("B");
                self.total += in_bytes(num, unit);
            }
            false
        }
    }

    fn advance(&mut self, fraction: f64, rate: Option<&str>, unit: Option<&str>) {
        self.downloading = true;
        self.fraction = self.fraction.max(fraction.min(1.0));
        self.rate = match (rate, unit) {
            (Some(r), Some(u)) => in_bytes(r, u),
            _ => 0.0,
        };
    }
}

#[derive(Default)]
pub struct LineReader {
    pending: Vec<u8>,
}

impl LineReader {
    pub fn feed(&mut self, data: &[u8]) -> Vec<String> {
        self.pending.extend_from_slice(data);
        let mut out = Vec::new();
        let mut start = 0;
        for (i, &b) in self.pending.iter().enumerate() {
            if b == b'\r' || b == b'\n' {
                let line = Self::plain(&self.pending[start..i]);
                if !line.trim().is_empty() {
                    out.push(line);
                }
                start = i + 1;
            }
        }
        self.pending.drain(..start);
        out
    }

    pub fn rest(&mut self) -> Vec<String> {
        let line = Self::plain(&self.pending);
        self.pending.clear();
        if !line.trim().is_empty() {
            vec![line]
        } else {
            Vec::new()
        }
    }

    fn plain(raw: &[u8]) -> String {
        let decoded = String::from_utf8_lossy(raw);
        let stripped = ESCAPE_RE.replace_all(&decoded, "");
        let normalized = stripped.replace('\u{00a0}', " ");
        let filtered: String = normalized
            .chars()
            .filter(|&c| c == '\t' || (!c.is_control() && c != '\u{200b}'))
            .collect();
        filtered.trim_end().to_string()
    }
}
