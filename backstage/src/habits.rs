//! What is learned about each app: how long it is usually left for, and so how long to wait
//! before it is paused. After omarchy-nap's `smart.py` (MIT, itscallssh).

use crate::held::write_whole;
use anyhow::Result;
use serde_json::{Map, Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::path::PathBuf;

const KEPT: usize = 24;
const APPS: usize = 500;
/// Woken sooner than this, pausing it cost more than it saved.
const RESTLESS: f64 = 60.0;
pub const LEAST: f64 = 60.0;
const MOST: f64 = 4.0;
/// Of one core.
const HEAVY: f64 = 0.25;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Habit {
    /// How long it was out of sight, each time it was come back to.
    pub gaps: Vec<f64>,
    pub restless: f64,
    pub pauses: u64,
    /// What was learned last, and the time of day it changed.
    pub wait: f64,
    pub changed: u64,
    /// The day it was last told about for using a lot.
    pub told: u64,
}

pub struct Habits {
    file: PathBuf,
    apps: BTreeMap<String, Habit>,
    unsaved: bool,
}

#[derive(Debug, Clone, Copy, Default)]
pub struct Now {
    /// What it uses out of sight, of one core.
    pub uses: f64,
    pub battery: bool,
    pub percent: Option<u64>,
    /// Another app fills the screen.
    pub fullscreen: bool,
}

fn part(sorted: &[f64], of: f64) -> f64 {
    let at = (sorted.len() - 1) as f64 * of;
    let (low, high) = (sorted[at.floor() as usize], sorted[at.ceil() as usize]);
    low + (high - low) * at.fract()
}

impl Habit {
    fn sorted(&self) -> Vec<f64> {
        let mut gaps = self.gaps.clone();
        gaps.sort_by(f64::total_cmp);
        gaps
    }

    /// How long to wait, and what moved it from `usual`.
    pub fn wait(&self, usual: f64, now: Now) -> (f64, Vec<&'static str>) {
        let usual = usual.max(LEAST);
        let (mut wait, mut why) = (usual, Vec::new());
        let gaps = self.sorted();
        if gaps.len() >= 3 {
            let [quarter, half, most] = [0.25, 0.5, 0.75].map(|of| part(&gaps, of));
            if half < usual * 1.5 && most > usual * 0.3 {
                // Often come back to soon after: long enough for most of the times.
                wait = wait.max((most * 1.15).min(usual * MOST));
                if wait > usual * 1.05 {
                    why.push("often");
                }
            } else if half > usual * 4.0 && quarter > usual * 2.0 {
                wait = (usual * 0.5).max(LEAST);
                why.push("seldom");
            }
        }
        if self.restless >= 1.0 {
            wait = (wait * (1.0 + 0.35 * self.restless.min(6.0))).min(usual * MOST);
            why.push("restless");
        }
        let mut shorter = 1.0;
        if now.uses >= HEAVY && !why.contains(&"often") && !why.contains(&"restless") {
            shorter *= 0.6;
            why.push("heavy");
        }
        if now.battery && now.percent.is_some_and(|percent| percent <= 20) {
            shorter *= 0.35;
            why.push("low");
        } else if now.battery {
            shorter *= 0.6;
            why.push("battery");
        }
        if now.fullscreen {
            shorter *= 0.5;
            why.push("fullscreen");
        }
        ((wait * shorter).clamp(LEAST, usual * MOST), why)
    }
}

impl Habits {
    pub fn read(file: PathBuf) -> Self {
        let text = fs::read_to_string(&file).unwrap_or_default();
        let kept: Value = serde_json::from_str(&text).unwrap_or_default();
        let number =
            |value: &Value, most: f64| value.as_f64().filter(|n| n.is_finite()).unwrap_or(0.0).clamp(0.0, most);
        let mut apps = BTreeMap::new();
        for (class, habit) in kept.as_object().into_iter().flatten().filter(|(_, habit)| habit.is_object()).take(APPS) {
            let gaps = habit["gaps"].as_array().into_iter().flatten().filter_map(Value::as_f64);
            let mut gaps: Vec<f64> = gaps.filter(|gap| (1.0..604_800.0).contains(gap)).collect();
            gaps.drain(..gaps.len().saturating_sub(KEPT));
            let habit = Habit {
                gaps,
                restless: number(&habit["restless"], 10.0),
                pauses: habit["pauses"].as_u64().unwrap_or(0),
                wait: number(&habit["wait"], 86_400.0),
                changed: habit["changed"].as_u64().unwrap_or(0),
                told: habit["told"].as_u64().unwrap_or(0),
            };
            apps.insert(class.clone(), habit);
        }
        Self { file, apps, unsaved: false }
    }

    pub fn save(&mut self) -> Result<()> {
        if !std::mem::take(&mut self.unsaved) {
            return Ok(());
        }
        if let Some(folder) = self.file.parent() {
            fs::create_dir_all(folder)?;
        }
        let write = |h: &Habit| json!({ "gaps": h.gaps, "restless": h.restless, "pauses": h.pauses, "wait": h.wait, "changed": h.changed, "told": h.told });
        let all: Map<String, Value> = self.apps.iter().map(|(class, habit)| (class.clone(), write(habit))).collect();
        write_whole(&self.file, &Value::Object(all).to_string())
    }

    pub fn of(&self, class: &str) -> Habit {
        self.apps.get(class).cloned().unwrap_or_default()
    }

    pub fn all(&self) -> impl Iterator<Item = (&String, &Habit)> {
        self.apps.iter()
    }

    pub fn change(&mut self, class: &str, change: impl FnOnce(&mut Habit)) {
        if class.is_empty() || self.apps.len() >= APPS && !self.apps.contains_key(class) {
            return;
        }
        change(self.apps.entry(class.to_owned()).or_default());
        self.unsaved = true;
    }

    pub fn came_back(&mut self, class: &str, gap: f64) {
        // A glance at another workspace says nothing.
        if gap >= 5.0 {
            self.change(class, |habit| {
                habit.gaps.push(gap.round());
                habit.gaps.drain(..habit.gaps.len().saturating_sub(KEPT));
            });
        }
    }

    pub fn paused(&mut self, class: &str) {
        self.change(class, |habit| {
            habit.pauses += 1;
            // Calm ones earn a restless one back, slowly.
            habit.restless = (habit.restless - 0.2).max(0.0);
        });
    }

    pub fn woke_after(&mut self, class: &str, slept: f64) {
        if slept < RESTLESS {
            self.change(class, |habit| habit.restless = (habit.restless + 1.0).min(10.0));
        }
    }

    pub fn forget(&mut self, class: Option<&str>) {
        match class {
            Some(class) => drop(self.apps.remove(class)),
            None => self.apps.clear(),
        }
        self.unsaved = true;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn left(gaps: &[f64]) -> Habit {
        Habit { gaps: gaps.to_vec(), ..Habit::default() }
    }

    const NOTHING: Now = Now { uses: 0.0, battery: false, percent: None, fullscreen: false };

    #[test]
    fn with_nothing_learned_it_is_as_set() {
        assert_eq!(Habit::default().wait(300.0, NOTHING), (300.0, vec![]));
        assert_eq!(left(&[10.0, 9000.0]).wait(300.0, NOTHING), (300.0, vec![]), "twice is no habit");
    }

    #[test]
    fn often_come_back_to_it_waits_longer() {
        let (wait, why) = left(&[200.0, 380.0, 400.0, 420.0, 390.0]).wait(300.0, NOTHING);
        assert!(wait > 420.0 && wait <= 1200.0 && why == ["often"], "{wait} {why:?}");
        let (wait, _) = left(&[100.0, 100.0, 100.0, 90000.0, 90000.0]).wait(300.0, NOTHING);
        assert!(wait <= 1200.0, "never more than four times as long");
    }

    #[test]
    fn left_for_hours_it_waits_shorter() {
        assert_eq!(left(&[7200.0, 9000.0, 20000.0]).wait(300.0, NOTHING), (150.0, vec!["seldom"]));
        assert_eq!(left(&[7200.0, 9000.0, 20000.0]).wait(60.0, NOTHING).0, 60.0);
    }

    #[test]
    fn a_glance_changes_nothing() {
        assert_eq!(left(&[20.0, 30.0, 10.0, 15.0]).wait(300.0, NOTHING), (300.0, vec![]));
    }

    #[test]
    fn restless_waits_longer_and_counts_more_than_heavy() {
        let habit = Habit { restless: 2.0, ..Habit::default() };
        let (wait, why) = habit.wait(300.0, Now { uses: 0.9, ..NOTHING });
        assert!((wait - 510.0).abs() < 0.01 && why == ["restless"]);
    }

    #[test]
    fn what_shortens_adds_up_but_never_under_a_minute() {
        let habit = Habit::default();
        let (wait, why) = habit.wait(300.0, Now { uses: 0.5, battery: true, percent: Some(60), fullscreen: true });
        assert!((wait - 60.0).abs() < 0.01 && why == ["heavy", "battery", "fullscreen"], "{wait}");
        assert_eq!(habit.wait(600.0, Now { battery: true, percent: Some(15), ..NOTHING }), (210.0, vec!["low"]));
        assert_eq!(habit.wait(600.0, Now { battery: true, ..NOTHING }), (360.0, vec!["battery"]));
    }

    #[test]
    fn it_is_kept_and_forgotten() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("a/habits.json");
        let mut habits = Habits::read(file.clone());
        (0..40).for_each(|at| habits.came_back("web", 100.0 + at as f64));
        habits.came_back("web", 2.0);
        habits.woke_after("web", 10.0);
        habits.woke_after("web", 100.0);
        habits.paused("web");
        habits.came_back("", 100.0);
        habits.save().unwrap();
        let mut habits = Habits::read(file.clone());
        let web = habits.of("web");
        assert_eq!((web.gaps.len(), web.gaps[23], web.pauses), (24, 139.0, 1));
        assert!((web.restless - 0.8).abs() < 0.01 && habits.all().count() == 1);
        habits.forget(Some("web"));
        habits.save().unwrap();
        assert_eq!(Habits::read(file).all().count(), 0);
    }

    #[test]
    fn whatever_is_in_the_file() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("habits.json");
        for text in [
            "",
            "[]",
            "{",
            "null",
            r#"{"a":1,"b":{"gaps":[1e999]}}"#,
            r#"{"a":{"gaps":["x",-5,1e300,60],"restless":"no","pauses":-1,"wait":1e300}}"#,
        ] {
            fs::write(&file, text).unwrap();
            let habit = Habits::read(file.clone()).of("a");
            assert!(habit.gaps.len() <= 1 && habit.restless == 0.0 && habit.wait <= 86_400.0);
            let (wait, _) = habit.wait(300.0, NOTHING);
            assert!((60.0..=1200.0).contains(&wait));
        }
    }
}
