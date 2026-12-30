//! What a busy core costs here, in watts, and how full the battery is. After omarchy-nap's
//! `energy.py` (MIT, itscallssh). All of it is an estimate, and is shown as one.

use serde_json::{Value, json};
use std::fs;
use std::path::{Path, PathBuf};

/// Of a busy core in a laptop, until it is known better.
const TYPICAL: f64 = 3.0;
const KEPT: usize = 240;

/// One look at the counters.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct Reading {
    /// Runs on battery, and what it draws then, all in all.
    pub draws: Option<f64>,
    pub percent: Option<u64>,
    /// The processor's own counters, in joules, with where each starts over. Many kernels
    /// only show them to an administrator.
    pub energy: Vec<(f64, f64)>,
    /// Core-seconds that anything ran.
    pub busy: f64,
}

fn text(path: &Path) -> String {
    fs::read_to_string(path).unwrap_or_default().trim().to_owned()
}

fn number(path: &Path) -> Option<f64> {
    text(path).parse().ok()
}

impl Reading {
    pub fn take() -> Self {
        let busy = text(Path::new("/proc/stat"));
        Self::from(Path::new("/sys/class/power_supply"), Path::new("/sys/class/powercap"), &busy)
    }

    pub fn from(supply: &Path, caps: &Path, stat: &str) -> Self {
        let list = |dir: &Path| -> Vec<PathBuf> {
            let mut all: Vec<PathBuf> =
                fs::read_dir(dir).into_iter().flatten().flatten().map(|entry| entry.path()).collect();
            all.sort();
            all
        };
        let (mut draws, mut percents) = (0.0, Vec::new());
        for battery in list(supply) {
            // A mouse has one as well.
            if text(&battery.join("type")) != "Battery" || text(&battery.join("scope")) == "Device" {
                continue;
            }
            percents.extend(number(&battery.join("capacity")));
            if text(&battery.join("status")) == "Discharging" {
                let get = |name: &str| number(&battery.join(name));
                let watts = get("power_now")
                    .map(|p| p / 1e6)
                    .or_else(|| Some(get("current_now")? * get("voltage_now")? / 1e12));
                draws += watts.unwrap_or(0.0).abs();
            }
        }
        let zone = |path: &PathBuf| {
            let name = path.file_name()?.to_str()?;
            let whole = name.starts_with("intel-rapl:") && name.matches(':').count() == 1;
            let max = number(&path.join("max_energy_range_uj")).unwrap_or(0.0);
            whole.then(|| Some((number(&path.join("energy_uj"))? / 1e6, max / 1e6))).flatten()
        };
        let times: Vec<f64> = stat
            .lines()
            .next()
            .unwrap_or_default()
            .split_whitespace()
            .skip(1)
            .take(8)
            .filter_map(|n| n.parse().ok())
            .collect();
        let idle: f64 = times.iter().skip(3).take(2).sum();
        Self {
            draws: (draws > 0.0).then_some(draws),
            percent: (!percents.is_empty())
                .then(|| (percents.iter().sum::<f64>() / percents.len() as f64).round() as u64),
            energy: list(caps).iter().filter_map(zone).collect(),
            busy: (times.iter().sum::<f64>() - idle) / 100.0,
        }
    }
}

#[derive(Default)]
pub struct Meter {
    last: Option<(f64, Reading)>,
    /// Busy cores and watts, from the processor's counters and from the battery.
    exact: Vec<(f64, f64)>,
    rough: Vec<(f64, f64)>,
    /// What the whole computer draws on battery.
    pub draw: Option<f64>,
}

/// How many watts each busy core adds, if the readings differ enough to say.
fn slope(points: &[(f64, f64)]) -> Option<f64> {
    if points.len() < 8 {
        return None;
    }
    let count = points.len() as f64;
    let (x, y) = points.iter().fold((0.0, 0.0), |sum, p| (sum.0 + p.0 / count, sum.1 + p.1 / count));
    let (low, high) = points.iter().fold((f64::MAX, f64::MIN), |s, p| (s.0.min(p.0), s.1.max(p.0)));
    let spread: f64 = points.iter().map(|p| (p.0 - x).powi(2)).sum();
    if high - low < 0.3 || spread <= 0.0 {
        return None;
    }
    let slope = points.iter().map(|p| (p.0 - x) * (p.1 - y)).sum::<f64>() / spread;
    (0.3..=40.0).contains(&slope).then_some(slope)
}

impl Meter {
    pub fn read(kept: &Value) -> Self {
        let points = |name: &str| {
            let pair = |v: &Value| {
                Some((
                    v[0].as_f64().filter(|x| (0.0..1024.0).contains(x))?,
                    v[1].as_f64().filter(|y| (0.0..2000.0).contains(y))?,
                ))
            };
            let mut all: Vec<_> = kept[name].as_array().into_iter().flatten().filter_map(pair).collect();
            all.drain(..all.len().saturating_sub(KEPT));
            all
        };
        let draw = kept["draw"].as_f64().filter(|draw| *draw > 0.0 && *draw < 500.0);
        Self { last: None, exact: points("exact"), rough: points("rough"), draw }
    }

    pub fn keep(&self) -> Value {
        json!({ "exact": self.exact, "rough": self.rough, "draw": self.draw })
    }

    pub fn see(&mut self, now: f64, new: Reading) {
        if let Some(draws) = new.draws {
            self.draw = Some(self.draw.map_or(draws, |draw| draw * 0.9 + draws * 0.1));
        }
        if let Some((then, old)) = self.last.replace((now, new.clone())).filter(|(then, _)| now - then > 1.0) {
            let time = now - then;
            let cores = (new.busy - old.busy) / time;
            if (0.0..1024.0).contains(&cores) {
                let (list, watts) = if !new.energy.is_empty() && new.energy.len() == old.energy.len() {
                    let used: f64 = old
                        .energy
                        .iter()
                        .zip(&new.energy)
                        .map(|(a, b)| if b.0 >= a.0 { b.0 - a.0 } else { b.0 + b.1 - a.0 })
                        .sum();
                    (&mut self.exact, Some(used.max(0.0) / time))
                } else {
                    (&mut self.rough, new.draws)
                };
                if let Some(watts) = watts {
                    list.push((cores, watts));
                    list.drain(..list.len().saturating_sub(KEPT));
                }
            }
        }
    }

    pub fn per_core(&self) -> (f64, bool) {
        let measured = slope(&self.exact).or_else(|| slope(&self.rough));
        (measured.unwrap_or(TYPICAL), measured.is_some())
    }

    /// How long the battery lasts longer for this much processor time not used.
    pub fn minutes(&self, core_seconds: f64) -> f64 {
        self.draw.map_or(0.0, |draw| core_seconds * self.per_core().0 / draw / 60.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn files(dir: &Path, name: &str, files: &[(&str, &str)]) {
        fs::create_dir_all(dir.join(name)).unwrap();
        files.iter().for_each(|(file, text)| fs::write(dir.join(name).join(file), format!("{text}\n")).unwrap());
    }

    #[test]
    fn laptops_desktops_and_mice() {
        let dir = tempfile::tempdir().unwrap();
        let (supply, caps) = (dir.path().join("supply"), dir.path().join("caps"));
        let take = || Reading::from(&supply, &caps, "cpu  100 0 100 9000 1000 0 0 0 5 5\ncpu0 1\n");
        assert_eq!(take(), Reading { busy: 2.0, ..Reading::default() });
        files(
            &supply,
            "hidpp",
            &[
                ("type", "Battery"),
                ("scope", "Device"),
                ("status", "Discharging"),
                ("capacity", "5"),
                ("power_now", "1000000"),
            ],
        );
        assert_eq!(take().percent, None);
        files(
            &supply,
            "BAT0",
            &[
                ("type", "Battery"),
                ("status", "Discharging"),
                ("capacity", "41"),
                ("current_now", "2000000"),
                ("voltage_now", "10000000"),
            ],
        );
        let is = take();
        assert_eq!((is.percent, is.draws), (Some(41), Some(20.0)));
        files(&supply, "BAT0", &[("status", "Charging"), ("power_now", "9000000")]);
        assert_eq!(take().draws, None);
        files(&caps, "intel-rapl:0", &[("energy_uj", "5000000"), ("max_energy_range_uj", "100000000")]);
        files(&caps, "intel-rapl:0:0", &[("energy_uj", "9000000")]);
        // One that isn't ours to read.
        files(&caps, "intel-rapl:1", &[("name", "package-1")]);
        assert_eq!(take().energy, [(5.0, 100.0)]);
    }

    #[test]
    fn a_core_costs_what_was_measured_once_that_says_something() {
        let mut meter = Meter::default();
        assert_eq!(meter.per_core(), (3.0, false));
        // 5 W at rest and 4 W for each busy core.
        let mut now = Reading { energy: vec![(0.0, 1000.0)], ..Reading::default() };
        for at in 0..12 {
            let cores = f64::from(at % 4);
            now.busy += cores * 30.0;
            now.energy[0].0 = (now.energy[0].0 + (5.0 + 4.0 * cores) * 30.0) % 1000.0;
            meter.see(f64::from(at) * 30.0, now.clone());
        }
        let (cost, measured) = meter.per_core();
        assert!((cost - 4.0).abs() < 0.01 && measured, "{cost}");
        assert_eq!(slope(&[(1.0, 5.0); 20]), None, "always the same says nothing");
        assert_eq!(
            slope(&(0..20).map(|x| (f64::from(x), 100.0 - f64::from(x))).collect::<Vec<_>>()),
            None,
            "a busy core gives no power"
        );
    }

    #[test]
    fn minutes_need_a_battery() {
        let mut meter = Meter::default();
        assert_eq!(meter.minutes(3600.0), 0.0);
        meter.see(0.0, Reading { draws: Some(18.0), ..Reading::default() });
        assert!((meter.minutes(3600.0) - 10.0).abs() < 0.01);
    }

    #[test]
    fn it_is_kept_and_nonsense_is_not() {
        let mut meter = Meter { draw: Some(12.0), ..Meter::default() };
        meter.rough = vec![(1.0, 9.0), (2.0, 12.0)];
        let again = Meter::read(&meter.keep());
        assert_eq!((again.rough, again.draw), (meter.rough, meter.draw));
        let odd = Meter::read(&json!({ "draw": -5, "exact": [[1, "x"], [1e9, 5], 7, [1, 2]], "rough": {} }));
        assert_eq!((odd.exact, odd.draw), (vec![(1.0, 2.0)], None));
    }
}
