//! What pausing and slowing saved, by the hour and all in all.

use crate::held::write_whole;
use crate::power::Meter;
use anyhow::Result;
use serde_json::{Value, json};
use std::collections::BTreeMap;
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

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Hour {
    /// Since 1970.
    pub at: u64,
    pub sum: Sum,
    /// How many minutes each app was slowed down or paused, by its class.
    pub apps: BTreeMap<String, f64>,
}

pub struct Saved {
    file: PathBuf,
    pub meter: Meter,
    pub all: Sum,
    /// While nobody was there.
    pub away: Sum,
    pub hours: Vec<Hour>,
    pub pauses: u64,
    pub since: u64,
    unsaved: bool,
}

impl Saved {
    pub fn read(file: PathBuf, now: u64) -> Self {
        let kept: Value =
            fs::read_to_string(&file).ok().and_then(|text| serde_json::from_str(&text).ok()).unwrap_or_default();
        let hour = |value: &Value| {
            let apps = value["apps"].as_object().into_iter().flatten();
            let minutes = |(class, minutes): (&String, &Value)| {
                Some((class.clone(), minutes.as_f64().filter(|n| n.is_finite() && *n > 0.0)?))
            };
            Some(Hour {
                at: value["hour"].as_u64().filter(|hour| *hour <= now / 3600)?,
                sum: Sum::read(value),
                apps: apps.filter_map(minutes).collect(),
            })
        };
        let mut hours: Vec<_> = kept["hours"].as_array().into_iter().flatten().filter_map(hour).collect();
        hours.sort_by_key(|hour| hour.at);
        hours.dedup_by_key(|hour| hour.at);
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
            .map(|hour| {
                let mut out = hour.sum.write();
                out["hour"] = json!(hour.at);
                out["apps"] = json!(hour.apps);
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
        self.hour(now).sum.add(sum);
    }

    /// An app was slowed down or paused for so many minutes.
    pub fn backstage(&mut self, now: u64, class: &str, minutes: f64) {
        *self.hour(now).apps.entry(class.to_owned()).or_default() += minutes;
    }

    fn hour(&mut self, now: u64) -> &mut Hour {
        self.unsaved = true;
        let at = now / 3600;
        // The clock may have been set back, too.
        self.hours.retain(|hour| hour.at <= at && at - hour.at < HOURS as u64);
        let which = self.hours.iter().position(|hour| hour.at == at).unwrap_or_else(|| {
            self.hours.push(Hour { at, ..Hour::default() });
            self.hours.len() - 1
        });
        &mut self.hours[which]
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
        saved.backstage(129 * 3600, "mail", 20.0);
        saved.backstage(129 * 3600 + 5, "mail", 5.0);
        saved.paused();
        saved.save().unwrap();
        let saved = Saved::read(file, 130 * 3600);
        assert_eq!(
            (saved.hours.len(), saved.hours[0].at, saved.hours[23].at, saved.hours[23].sum.paused),
            (24, 106, 129, 11.0)
        );
        assert_eq!(saved.hours[23].apps, BTreeMap::from([("mail".to_owned(), 25.0)]));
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
        fs::write(&file, r#"{"all":{"processor":-5,"battery":"x"},"hours":[{"hour":9e9},{"hour":3,"processor":7,"apps":{"a":-1,"b":"x"}},{"hour":3},4],"since":-1,"meter":[]}"#).unwrap();
        let mut saved = Saved::read(file, 5 * 3600);
        assert_eq!((saved.all, saved.hours.len(), saved.since), (Sum::default(), 1, 18_000));
        assert!(saved.hours[0].apps.is_empty());
        saved.add(2 * 3600, 1.0, 1.0, true, false);
        let sum = Sum { processor: 1.0, battery: 0.0, paused: 1.0 };
        assert_eq!(saved.hours, [Hour { at: 2, sum, apps: BTreeMap::new() }]);
    }
}
