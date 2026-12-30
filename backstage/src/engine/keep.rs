//! What is kept of what happened: habits, savings, memory handed back, and the few things
//! the user is told.

use super::*;
use crate::habits;
use crate::power::Reading;

/// What an app used out of sight, and what it has had handed back.
#[derive(Debug, Clone, Default)]
pub(super) struct Kept {
    /// Out of sight, of one core, and since when it was a lot.
    pub uses: f64,
    pub heavy_since: Option<f64>,
    /// When it was last looked at, and what it had used by then.
    seen: Option<(f64, u64)>,
    pub paused_at: Option<f64>,
    /// What it had in memory as it was paused, and when some was last handed back.
    memory: u64,
    handed_at: f64,
    /// How often in a row it was found waiting for memory.
    starved: u32,
}

const MINUTE: f64 = 60.0;
/// Memory is only asked back of what sleeps for long, and has something to give.
const LONG: f64 = 1800.0;
const SOON: f64 = 600.0;
const BIG: u64 = 200 << 20;
const PIECE: u64 = 256 << 20;
/// Half a core, for ten minutes, unseen.
const A_LOT: f64 = 0.5;
const TOO_LONG: f64 = 600.0;

impl<G: Ground> Engine<G> {
    fn name(&mut self, app: &App) -> String {
        self.entries.find(&app.class).map_or(app.class.clone(), |entry| entry.name)
    }

    pub(super) fn wait_for(&self, app: &App) -> (f64, Vec<&'static str>) {
        let usual = self.settings.number("pauseAfter") * 60.0;
        if !self.settings.is("learn") {
            return (usual, Vec::new());
        }
        let low = self.percent.is_some_and(|percent| percent <= 20);
        // Where pausing is for battery only, the time that is set is the time on battery.
        let both = self.settings.hidden(false).pause;
        let now = habits::Now {
            uses: self.kept.get(&app.key).map_or(0.0, |kept| kept.uses),
            battery: self.battery && (both || low),
            percent: self.percent,
            fullscreen: self.look.fullscreen && !self.in_use(app),
        };
        self.habits.of(&app.class).wait(usual, now)
    }

    /// Before the levels change: `before` is how the app was until now.
    pub(super) fn learn(&mut self, app: &App, before: &Track, now: f64) {
        let time = now * self.hurry;
        let after = self.tracks.get(&app.key).cloned().unwrap_or_default();
        let clock = self.ground.clock();
        if before.level != Level::Paused && after.level == Level::Paused {
            let memory = app.units.iter().map(|unit| self.ground.memory(unit)).sum();
            let kept = self.kept.entry(app.key.clone()).or_default();
            (kept.paused_at, kept.memory, kept.handed_at, kept.heavy_since) = (Some(time), memory, time, None);
            // One the user paused says nothing about its habits.
            if after.by_hand == ByHand::No {
                self.habits.paused(&app.class);
            }
            self.saved.paused();
            self.minute_at = self.minute_at.min(now + MINUTE / self.hurry);
        }
        let back = before.hidden_since.is_some() && after.hidden_since.is_none() && app.shown();
        let slept = self.kept.get(&app.key).and_then(|kept| kept.paused_at).map(|at| time - at);
        // After being away everything is come back to, which says nothing of any one app.
        let was_away = self.away_until >= time - 1.0;
        if back && self.settings.is("learn") && !was_away && before.by_hand == ByHand::No {
            let (old, _) =
                self.habits.of(&app.class).wait(self.settings.number("pauseAfter") * 60.0, habits::Now::default());
            self.habits.came_back(&app.class, before.hidden_since.map_or(0.0, |since| time - since));
            if before.level == Level::Paused
                && let Some(slept) = slept
            {
                self.habits.woke_after(&app.class, slept);
            }
            let (new, _) =
                self.habits.of(&app.class).wait(self.settings.number("pauseAfter") * 60.0, habits::Now::default());
            if (new - old).abs() > old * 0.1 {
                self.habits.change(&app.class, |habit| (habit.wait, habit.changed) = (new, clock));
            }
        }
        if after.level != Level::Paused
            && let Some(kept) = self.kept.get_mut(&app.key)
        {
            kept.paused_at = None;
        }
        if app.shown()
            && self.covered.is_none()
            && let Some(kept) = self.kept.get_mut(&app.key)
        {
            *kept = Kept { starved: kept.starved, ..Kept::default() };
        }
    }

    /// Once a minute, while anything is out of sight or has a memory limit.
    pub(super) fn minute(&mut self, now: f64) -> f64 {
        let time = now * self.hurry;
        let hidden = self.tracks.values().any(|track| track.level != Level::Full);
        let limited = self.holding.values().any(|holding| holding.is.limits.memory.is_some());
        if !hidden && !limited {
            self.minute_at = NEVER;
            self.minute_was = None;
            return NEVER;
        }
        if self.minute_at == NEVER {
            self.minute_at = now + MINUTE / self.hurry;
        }
        if now < self.minute_at {
            return self.minute_at;
        }
        self.minute_at = now + MINUTE / self.hurry;
        let past = self.minute_was.replace(time).map_or(MINUTE, |was| (time - was).clamp(0.0, 10.0 * MINUTE));

        let reading = self.ground.reading();
        self.percent = reading.percent;
        self.saved.meter.see(time, reading);
        let away = self.covered.is_some() || self.idle.is_some();
        let short = self.settings.text("memory") == "short" && self.ground.short();
        for app in self.apps.clone() {
            let level = self.tracks.get(&app.key).map_or(Level::Full, |track| track.level);
            let used: u64 = app.units.iter().map(|unit| self.ground.used(unit)).sum();
            let mut kept = self.kept.get(&app.key).cloned().unwrap_or_default();
            let since = kept.seen.replace((time, used)).filter(|(at, _)| time - at > 5.0);
            let spent = since.map_or(0.0, |(_, was)| used.saturating_sub(was) as f64 / 1e6);
            let took = since.map_or(past, |(at, _)| time - at);
            if level != Level::Full {
                self.saved.backstage(self.ground.clock(), &app.class, took / 60.0);
            }
            match level {
                Level::Full => {}
                Level::Slowed => {
                    kept.uses = spent / took;
                    let heavy = kept.uses >= A_LOT && self.tracks[&app.key].busy.is_empty();
                    kept.heavy_since = heavy.then(|| kept.heavy_since.unwrap_or(time));
                }
                Level::Paused => {
                    if self.tracks[&app.key].by_hand == ByHand::No || kept.uses > 0.0 {
                        let not_used = (kept.uses * took - spent).max(0.0);
                        self.saved.add(self.ground.clock(), not_used, took / 60.0, self.battery, away);
                    }
                    self.hand_back(&app, &mut kept, short, time);
                }
            }
            if kept.heavy_since.is_some_and(|since| time - since >= TOO_LONG) {
                self.tell_heavy(&app, kept.uses);
                kept.heavy_since = None;
            }
            self.watch_limit(&app, &mut kept);
            if level != Level::Full || app.units.iter().any(|unit| self.holding.contains_key(unit)) {
                self.kept.insert(app.key.clone(), kept);
            }
        }
        self.write_down();
        self.minute_at
    }

    pub(super) fn write_down(&mut self) {
        for problem in [self.habits.save(), self.saved.save()].into_iter().filter_map(Result::err) {
            eprintln!("what was learned can't be kept: {problem:#}");
        }
    }

    fn hand_back(&mut self, app: &App, kept: &mut Kept, short: bool, time: f64) {
        let always = self.settings.text("memory") == "always";
        let slept = kept.paused_at.map_or(0.0, |at| time - at);
        if !(always || short) || slept < LONG || time - kept.handed_at < SOON || kept.memory < BIG {
            return;
        }
        for unit in &app.units {
            let (has, all) = (self.ground.memory(unit), app.units.len() as u64);
            // Never below half of what it had, so it is itself again soon after it wakes.
            let may = has.saturating_sub(kept.memory / 2 / all);
            let piece = (has / 10).min(PIECE).min(may);
            if piece > 1 << 20 {
                self.ground.reclaim(unit, piece);
            }
        }
        kept.handed_at = time;
    }

    fn tell_heavy(&mut self, app: &App, uses: f64) {
        let today = self.ground.clock() / 86400;
        if !self.settings.is("notice") || self.habits.of(&app.class).told == today {
            return;
        }
        self.habits.change(&app.class, |habit| habit.told = today);
        let name = self.name(app);
        let text = format!("It has used {:.0}% of a processor core for ten minutes, out of sight.", uses * 100.0);
        self.ground.tell(&format!("{name} is busy"), &text, "Send backstage", &["anarchy-backstage", "now", &app.key]);
    }

    /// An app that is held back so much by its limit that it stands still should not look
    /// like it broke.
    fn watch_limit(&mut self, app: &App, kept: &mut Kept) {
        let limited = app
            .units
            .iter()
            .any(|unit| self.holding.get(unit).is_some_and(|h| h.is.limits.memory.is_some() && !h.is.frozen));
        let starved = limited && app.units.iter().any(|unit| self.ground.starved(unit) > 20.0);
        kept.starved = if starved { kept.starved + 1 } else { 0 };
        if kept.starved == 2 {
            let name = self.name(app);
            let text = "It needs more memory than its limit gives it, and is very slow because of that.";
            self.ground.tell(
                &format!("{name} is held back"),
                text,
                "Lift the limit",
                &["anarchy-backstage", "limit", &app.key, "--memory", "none"],
            );
        }
    }

    pub(super) fn reading_now(&mut self) {
        let reading: Reading = self.ground.reading();
        self.percent = reading.percent;
    }

    pub(super) fn what_is_kept(&self, out: &mut Value) {
        let usual = self.settings.number("pauseAfter") * 60.0;
        let mut habits = Vec::new();
        for (class, habit) in self.habits.all().filter(|(_, habit)| habit.gaps.len() >= 3 || habit.restless >= 1.0) {
            let (wait, why) = habit.wait(usual, habits::Now::default());
            let mut gaps = habit.gaps.clone();
            gaps.sort_by(f64::total_cmp);
            habits.push(json!({ "class": class, "returns": gaps.len(), "typical": gaps.get(gaps.len() / 2), "wait": wait.round(),
                "why": why, "pauses": habit.pauses, "changed": habit.changed }));
        }
        out["habits"] = json!(habits);
        out["saved"] = self.saved.write(false);
        let handed: u64 = self.kept.values().filter(|kept| kept.paused_at.is_some()).map(|kept| kept.memory).sum();
        let mut has = 0;
        for app in self.apps.iter().filter(|app| self.kept.get(&app.key).is_some_and(|kept| kept.paused_at.is_some())) {
            has += app.units.iter().filter_map(|unit| self.memory_seen.get(unit)).sum::<u64>();
        }
        out["saved"]["memory"] = json!(handed.saturating_sub(has));
    }
}
