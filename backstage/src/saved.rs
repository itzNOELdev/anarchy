//! What pausing and slowing saved, by the hour and all in all.

use crate::held::write_whole;
use crate::power::Meter;
use anyhow::Result;
use serde_json::{Value, json};
use std::fs;
use std::path::PathBuf;

const HOURS: usize = 24;

/// Core-seconds not used, battery minutes that makes, and minutes apps were paused.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct Sum {
    pub processor: f64,
    pub battery: f64,
    pub paused: f64,
}

impl Sum {
    fn add(&mut self, other: Self) {
        self.processor += other.processor;
        self.battery += other.battery;
        self.paused += other.paused;
    }

    fn write(self) -> Value {
        json!({ "processor": self.processor, "battery": self.battery, "paused": self.paused })
    }

    fn read(value: &Value) -> Self {
        let get = |name: &str| value[name].as_f64().filter(|n| n.is_finite() && *n >= 0.0).unwrap_or(0.0);
        Self { processor: get("processor"), battery: get("battery"), paused: get("paused") }
    }
}

pub struct Saved {
    file: PathBuf,
    pub meter: Meter,
    pub all: Sum,
    /// While nobody was there.
    pub away: Sum,
    /// The hour since 1970, and what it saved.
    pub hours: Vec<(u64, Sum)>,
    pub pauses: u64,
    pub since: u64,
    unsaved: bool,
}

impl Saved {
    pub fn read(file: PathBuf, now: u64) -> Self {
        let kept: Value =
            fs::read_to_string(&file).ok().and_then(|text| serde_json::from_str(&text).ok()).unwrap_or_default();
        let hour = |value: &Value| Some((value["hour"].as_u64().filter(|hour| *hour <= now / 3600)?, Sum::read(value)));
        let mut hours: Vec<_> = kept["hours"].as_array().into_iter().flatten().filter_map(hour).collect();
        hours.sort_by_key(|(hour, _)| *hour);
        hours.dedup_by_key(|(hour, _)| *hour);
        Self {
            file,
            meter: Meter::read(&kept["meter"]),
            all: Sum::read(&kept["all"]),
            away: Sum::read(&kept["away"]),
            hours,
            pauses: kept["pauses"].as_u64().unwrap_or(0),
            since: kept["since"].as_u64().filter(|since| *since > 0).unwrap_or(now),
            unsaved: false,
        }
    }

    pub fn save(&mut self) -> Result<()> {
        if !std::mem::take(&mut self.unsaved) {
            return Ok(());
        }
        if let Some(folder) = self.file.parent() {
            fs::create_dir_all(folder)?;
        }
        write_whole(&self.file, &self.write(true).to_string())
    }

    pub fn write(&self, meter: bool) -> Value {
        let hours: Vec<Value> = self
            .hours
            .iter()
            .map(|(hour, sum)| {
                let mut out = sum.write();
                out["hour"] = json!(hour);
                out
            })
            .collect();
        let (cost, measured) = self.meter.per_core();
        let mut out = json!({ "all": self.all.write(), "away": self.away.write(), "hours": hours, "pauses": self.pauses,
            "since": self.since, "watts": cost, "measured": measured });
        if meter {
            out["meter"] = self.meter.keep();
        }
        out
    }

    pub fn add(&mut self, now: u64, processor: f64, paused: f64, on_battery: bool, away: bool) {
        let battery = if on_battery { self.meter.minutes(processor) } else { 0.0 };
        let sum = Sum { processor, battery, paused };
        self.all.add(sum);
        if away {
            self.away.add(sum);
        }
        let hour = now / 3600;
        match self.hours.iter_mut().find(|(at, _)| *at == hour) {
            Some((_, was)) => was.add(sum),
            None => self.hours.push((hour, sum)),
        }
        // The clock may have been set back, too.
        self.hours.retain(|(at, _)| *at <= hour && hour - at < HOURS as u64);
        self.unsaved = true;
    }

    pub fn paused(&mut self) {
        self.pauses += 1;
        self.unsaved = true;
    }

    pub fn forget(&mut self, now: u64) {
        let meter = Meter::read(&self.meter.keep());
        *self = Self::read(PathBuf::new(), now);
        self.meter = meter;
        self.unsaved = true;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn by_the_hour_for_a_day() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("a/saved.json");
        let mut saved = Saved::read(file.clone(), 360_000);
        saved.meter.draw = Some(18.0);
        for hour in 100..130 {
            saved.add(hour * 3600, 3600.0, 10.0, hour == 129, hour < 110);
            saved.add(hour * 3600 + 60, 0.0, 1.0, false, false);
        }
        saved.paused();
        saved.save().unwrap();
        let saved = Saved::read(file, 130 * 3600);
        assert_eq!(
            (saved.hours.len(), saved.hours[0].0, saved.hours[23].0, saved.hours[23].1.paused),
            (24, 106, 129, 11.0)
        );
        assert_eq!(
            (saved.all.processor, saved.away.processor, saved.pauses, saved.since),
            (108_000.0, 36_000.0, 1, 360_000)
        );
        assert!((saved.all.battery - 10.0).abs() < 0.01, "only what was saved on battery is battery time");
    }

    #[test]
    fn a_clock_set_back_and_nonsense() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("saved.json");
        fs::write(&file, r#"{"all":{"processor":-5,"battery":"x"},"hours":[{"hour":9e9},{"hour":3,"processor":7},{"hour":3},4],"since":-1,"meter":[]}"#).unwrap();
        let mut saved = Saved::read(file, 5 * 3600);
        assert_eq!((saved.all, saved.hours.len(), saved.since), (Sum::default(), 1, 18_000));
        saved.add(2 * 3600, 1.0, 1.0, true, false);
        assert_eq!(saved.hours, [(2, Sum { processor: 1.0, battery: 0.0, paused: 1.0 })]);
    }
}
