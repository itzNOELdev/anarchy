//! What level an app is at, and when to look at it again. Nothing here touches anything:
//! it is told what is so, and answers what should be.

use crate::settings::{Hidden, Settings};

#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub enum Level {
    #[default]
    Full,
    Slowed,
    Paused,
}

/// Something an app does that must go on.
#[derive(Debug, Clone, PartialEq)]
pub struct Busy {
    /// `sound`, `command`, … and after a colon, which.
    pub why: String,
    /// It shouldn't even be slowed for it.
    pub full: bool,
}

/// What is so for the whole desktop.
#[derive(Debug, Clone, Default)]
pub struct Moment {
    /// In seconds, from whenever.
    pub now: f64,
    pub battery: bool,
    /// Since when the screen is locked or dark.
    pub covered: Option<f64>,
    /// Since when nobody touched anything.
    pub idle: Option<f64>,
    /// Every window is on show, in the overview or while switching windows.
    pub looking: bool,
}

/// What is so for one app.
#[derive(Debug, Clone, Default)]
pub struct About {
    pub holdable: bool,
    pub shown: bool,
    pub in_use: bool,
    /// What the user said of this app.
    pub hidden: Option<Hidden>,
    /// It is on the list of what always runs at full speed.
    pub listed: bool,
    /// How long it is left before it is paused, in seconds.
    pub wait: f64,
}

#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub enum ByHand {
    #[default]
    No,
    /// Until it is looked at.
    Hidden,
    /// Until it is looked at anew: it was paused in plain sight.
    Seen { left: bool },
}

#[derive(Debug, Clone, Default)]
pub struct Track {
    pub level: Level,
    /// Why it is at that level.
    pub why: String,
    pub hidden_since: Option<f64>,
    /// When it will be paused, if nothing comes up.
    pub due: Option<f64>,
    pub by_hand: ByHand,
    /// Woken by the user, and left alone until then.
    pub kept_until: f64,
    pub busy: Vec<Busy>,
    pub check_at: f64,
    /// The last check was one good enough to pause it on.
    thorough: bool,
    last_busy: Option<f64>,
}

/// What a check answers that needs a second one, `MEASURE` seconds later.
pub const MEASURING: &str = "measuring";
pub const MEASURE: f64 = 3.0;

/// Long enough for a look at another workspace to change nothing.
pub const SLOW_AFTER: f64 = 10.0;
const CHECK_EVERY: f64 = 60.0;
/// After what kept it awake ends.
const QUIET: f64 = 20.0;
pub const NEVER: f64 = f64::INFINITY;

impl Track {
    pub fn off(by_hand: ByHand) -> Self {
        Self { why: "off".into(), by_hand, ..Self::default() }
    }

    /// Something was heard of it, so what it does has to be found out anew.
    pub fn poke(&mut self) {
        self.check_at = 0.0;
    }

    fn at(&mut self, level: Level, why: &str) {
        self.level = level;
        why.clone_into(&mut self.why);
    }

    /// Settles its level, and answers when it has to be looked at again. `check` finds out
    /// what it is doing; it takes some work, so it is only asked for when it matters.
    pub fn step(
        &mut self,
        app: &About,
        settings: &Settings,
        moment: &Moment,
        check: impl FnOnce(bool) -> Vec<Busy>,
    ) -> f64 {
        let now = moment.now;
        self.due = None;
        if !app.holdable {
            self.at(Level::Full, "outside");
            return NEVER;
        }
        if let ByHand::Seen { left } = self.by_hand {
            if app.in_use && left {
                self.by_hand = ByHand::No;
            } else {
                self.by_hand = ByHand::Seen { left: left || !app.in_use };
                self.at(Level::Paused, "hand");
                return NEVER;
            }
        }
        let away = match settings.text("away").as_str() {
            "always" => true,
            "battery" => moment.battery,
            _ => false,
        };
        let after = settings.number("awayAfter");
        let covered = moment.covered.filter(|_| away);
        let mut again = NEVER;
        if app.shown {
            match covered {
                Some(since) if now >= since + after => {}
                _ => {
                    self.hidden_since = None;
                    self.busy.clear();
                    (self.last_busy, self.by_hand, self.thorough) = (None, ByHand::No, false);
                    self.check_at = 0.0;
                    self.at(Level::Full, "shown");
                    return covered.map_or(NEVER, |since| since + after);
                }
            }
        }
        // What is on screen went out of sight as the screen was locked.
        let since = *self.hidden_since.get_or_insert(covered.filter(|_| app.shown).unwrap_or(now));
        if moment.looking {
            self.at(Level::Full, "shown");
            return NEVER;
        }
        if self.by_hand == ByHand::Hidden {
            self.at(Level::Paused, "hand");
            return NEVER;
        }
        if now < self.kept_until {
            self.at(Level::Full, "woken");
            return self.kept_until;
        }
        let nothing = Hidden { slow: false, pause: false };
        if app.hidden == Some(nothing) || app.hidden.is_none() && app.listed {
            self.at(Level::Full, "full");
            return NEVER;
        }
        let idle = moment.idle.filter(|_| away);
        let mode = match app.hidden {
            Some(own) => own,
            None if covered.is_some() || idle.is_some() => Hidden { pause: true, ..settings.hidden(moment.battery) },
            None => settings.hidden(moment.battery),
        };
        if mode == nothing {
            self.at(Level::Full, "left");
            return NEVER;
        }
        // Someone who is away won't be back in a moment, so there is less to wait for.
        let mut pause_at = since + app.wait;
        if let Some(gone) = covered {
            pause_at = pause_at.min(gone.max(since) + after);
        }
        if let Some(gone) = idle {
            pause_at = pause_at.min(gone.max(since) + after);
        }
        let slow_at = if mode.slow { since + SLOW_AFTER } else { NEVER };
        let pause_at = if mode.pause { pause_at } else { NEVER };
        if now < slow_at && now < pause_at {
            self.at(Level::Full, "leaving");
            self.due = mode.pause.then_some(pause_at);
            return slow_at.min(pause_at);
        }

        // Nothing starts in what is paused but what is heard of, so it needs no other check.
        let paused = self.level == Level::Paused && now >= pause_at;
        if paused && self.check_at > 0.0 {
            return NEVER;
        }
        let pausing = now >= pause_at && !paused;
        if now >= self.check_at || pausing && !self.thorough {
            self.busy = check(pausing);
            self.thorough = pausing;
            let measuring = self.busy.iter().any(|busy| busy.why == MEASURING);
            self.check_at = now + if measuring { MEASURE } else { CHECK_EVERY };
            if !measuring && !self.busy.is_empty() {
                self.last_busy = Some(now);
            }
        }
        let pause_at = self.last_busy.map_or(pause_at, |busy| pause_at.max(busy + QUIET));
        if let Some(busy) = self.busy.iter().find(|busy| busy.full).cloned() {
            self.at(Level::Full, &busy.why);
            return self.check_at;
        }
        if self.busy.is_empty() && now >= pause_at {
            self.at(Level::Paused, "paused");
            return NEVER;
        }
        again = f64::min(again, self.check_at);
        if self.busy.is_empty() && mode.pause {
            self.due = Some(pause_at);
            again = again.min(pause_at);
        }
        let why =
            self.busy.iter().find(|busy| busy.why != MEASURING).map_or("slowed".to_owned(), |busy| busy.why.clone());
        self.at(if mode.slow { Level::Slowed } else { Level::Full }, &why);
        again
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::settings::tests::settings;
    use serde_json::{Value, json};

    struct Try {
        track: Track,
        about: About,
        moment: Moment,
        settings: Settings,
        busy: Vec<Busy>,
    }

    fn try_with(own: Value) -> Try {
        let about = About { holdable: true, wait: 300.0, ..About::default() };
        Try { track: Track::default(), about, moment: Moment::default(), settings: settings(own), busy: vec![] }
    }

    impl Try {
        /// Goes on in time, from one moment it asked to be looked at to the next.
        fn until(&mut self, end: f64) -> Level {
            loop {
                let busy = self.busy.clone();
                let next = self.track.step(&self.about, &self.settings, &self.moment, |_| busy);
                assert!(next > self.moment.now, "it asks to be looked at again right away, forever");
                if next > end {
                    self.moment.now = end;
                    return self.track.level;
                }
                self.moment.now = next;
            }
        }
    }

    fn busy(why: &str, full: bool) -> Vec<Busy> {
        vec![Busy { why: why.into(), full }]
    }

    #[test]
    fn plugged_in_it_is_slowed_and_never_paused() {
        let mut app = try_with(json!({}));
        app.about.shown = true;
        assert_eq!(app.until(100.0), Level::Full);
        app.about.shown = false;
        assert_eq!(app.until(105.0), Level::Full);
        assert_eq!(app.until(111.0), Level::Slowed);
        assert_eq!(app.until(90000.0), Level::Slowed);
        app.about.shown = true;
        assert_eq!(app.until(90000.0), Level::Full);
    }

    #[test]
    fn on_battery_it_is_paused_later() {
        let mut app = try_with(json!({}));
        app.moment.battery = true;
        assert_eq!(app.until(299.0), Level::Slowed);
        assert_eq!(app.track.due, Some(300.0));
        assert_eq!(app.until(301.0), Level::Paused);
        app.moment.looking = true;
        assert_eq!(app.until(302.0), Level::Full);
    }

    #[test]
    fn what_is_busy_goes_on() {
        let mut app = try_with(json!({ "plugged": "slow-pause" }));
        app.busy = busy("downloads", false);
        assert_eq!(app.until(1000.0), Level::Slowed);
        assert_eq!(app.track.why, "downloads");
        app.busy = busy("sound", true);
        assert_eq!(app.until(1100.0), Level::Full);
        // It ends, and a little later nothing keeps it.
        app.busy.clear();
        assert_eq!(app.until(1200.0), Level::Paused);
        // A call comes in, and whoever heard it says so.
        app.busy = busy("sound", true);
        app.track.poke();
        assert_eq!(app.until(1201.0), Level::Full);
    }

    #[test]
    fn it_is_measured_before_it_is_paused_and_never_after() {
        let mut app = try_with(json!({ "plugged": "pause" }));
        app.busy = busy(MEASURING, false);
        assert_eq!(app.until(302.0), Level::Full);
        app.busy.clear();
        assert_eq!(app.until(304.0), Level::Paused);
        app.busy = busy("downloads", false);
        app.moment.now = 5000.0;
        assert_eq!(app.until(5001.0), Level::Paused);
    }

    #[test]
    fn away_pauses_what_is_on_screen_too() {
        let mut app = try_with(json!({ "away": "always" }));
        app.about.shown = true;
        app.until(1000.0);
        app.moment.covered = Some(1000.0);
        assert_eq!(app.until(1059.0), Level::Full);
        assert_eq!(app.until(1061.0), Level::Paused);
        app.moment.covered = None;
        assert_eq!(app.until(1061.0), Level::Full);
        // Plugged in, that is only so where it was asked for.
        let mut app = try_with(json!({}));
        app.about.shown = true;
        app.moment.covered = Some(0.0);
        assert_eq!(app.until(9999.0), Level::Full);
    }

    #[test]
    fn nobody_there_makes_the_wait_shorter() {
        let mut app = try_with(json!({}));
        app.moment.battery = true;
        app.until(20.0);
        app.moment.idle = Some(20.0);
        assert_eq!(app.until(79.0), Level::Slowed);
        assert_eq!(app.until(81.0), Level::Paused);
    }

    #[test]
    fn its_own_rule_wins() {
        let mut app = try_with(json!({}));
        app.about.hidden = Some(Hidden { slow: false, pause: true });
        assert_eq!(app.until(299.0), Level::Full);
        assert_eq!(app.until(301.0), Level::Paused);
        let mut app = try_with(json!({ "plugged": "pause" }));
        app.about.listed = true;
        assert_eq!(app.until(9999.0), Level::Full);
        app.about.hidden = Some(Hidden { slow: true, pause: false });
        assert_eq!(app.until(9999.0), Level::Slowed);
    }

    #[test]
    fn paused_by_hand_until_it_is_looked_at_anew() {
        let mut app = try_with(json!({}));
        (app.about.shown, app.about.in_use) = (true, true);
        app.track.by_hand = ByHand::Seen { left: false };
        assert_eq!(app.until(10.0), Level::Paused);
        app.about.in_use = false;
        assert_eq!(app.until(20.0), Level::Paused);
        app.about.in_use = true;
        assert_eq!(app.until(20.0), Level::Full);
        // One that is hidden comes back by being shown, whatever it is doing.
        (app.about.shown, app.about.in_use) = (false, false);
        app.busy = busy("sound", true);
        app.track.by_hand = ByHand::Hidden;
        assert_eq!(app.until(9999.0), Level::Paused);
        app.about.shown = true;
        assert_eq!(app.until(9999.0), Level::Full);
    }

    #[test]
    fn woken_by_hand_it_is_left_alone_for_a_while() {
        let mut app = try_with(json!({ "plugged": "pause" }));
        assert_eq!(app.until(400.0), Level::Paused);
        app.track.kept_until = 1000.0;
        assert_eq!(app.until(999.0), Level::Full);
        assert_eq!(app.until(1001.0), Level::Paused);
    }

    #[test]
    fn what_has_no_unit_of_its_own_is_never_touched() {
        let mut app = try_with(json!({ "plugged": "pause" }));
        app.about.holdable = false;
        app.track.by_hand = ByHand::Hidden;
        assert_eq!(app.until(9999.0), Level::Full);
    }
}
