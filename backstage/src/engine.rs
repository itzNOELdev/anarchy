//! Holds every app at the level it should be at, and lets go of it in time.

mod keep;
mod talk;
#[cfg(test)]
mod tests;

use crate::apps::{self, App};
use crate::bus::Limits;
use crate::cores::{Cores, parse_list, write_list};
use crate::entries::Entries;
use crate::ground::{Ground, There};
use crate::habits::Habits;
use crate::held::{Entry, Held};
use crate::hypr::Look;
use crate::level::{About, ByHand, Level, Moment, NEVER, Track};
use crate::saved::Saved;
use crate::settings::{self, Hidden, Rule, Settings};
use crate::watch::{Event, Media};
use anyhow::{Context, Result, bail};
use serde_json::{Map, Value, json};
use std::collections::{BTreeMap, BTreeSet, HashMap, HashSet};
use std::path::Path;
use std::sync::mpsc::Sender;

/// What a unit should be, or is.
#[derive(Debug, Clone, Default, PartialEq)]
pub struct State {
    pub frozen: bool,
    pub limits: Limits,
}

#[derive(Debug, Clone, Default)]
struct Holding {
    inode: u64,
    is: State,
    /// It is let run for a moment, and will be frozen again.
    breathing: bool,
    /// What last went wrong, and when to try again.
    failed: Option<(String, f64)>,
}

#[derive(Debug, Default)]
struct Breath {
    next: f64,
    until: Option<f64>,
    began: f64,
    used: u64,
    since: f64,
}

/// Something else that needs the computer for one app, as Game Mode does.
#[derive(Debug, Clone, Default)]
struct Hold {
    name: String,
    /// The window's address, its process, or a name.
    app: String,
}

struct Watcher {
    answer: Sender<String>,
    full: bool,
    looks: u32,
    said: String,
}

pub struct Engine<G: Ground> {
    pub ground: G,
    pub settings: Settings,
    pub cores: Cores,
    slice: String,
    held: Held,
    entries: Entries,
    look: Look,
    /// Hyprland couldn't be asked.
    blind: bool,
    look_again: bool,
    group_again: bool,
    /// Units come in bursts as an app starts, and are looked at together.
    group_at: f64,
    pub apps: Vec<App>,
    pub tracks: HashMap<String, Track>,
    holding: BTreeMap<String, Holding>,
    breaths: HashMap<String, Breath>,
    media: Media,
    /// Apps that made a sound at some time, so the media keys may be for them.
    played: HashSet<String>,
    copied: Option<String>,
    battery: bool,
    saver: bool,
    covered: Option<f64>,
    idle: Option<f64>,
    looking: bool,
    leaving: bool,
    resting_until: f64,
    gasping_until: f64,
    patience: Option<f64>,
    once: HashMap<String, Map<String, Value>>,
    holds: BTreeMap<u64, Hold>,
    watchers: HashMap<u64, Watcher>,
    tell_at: f64,
    /// Every unit there is, with or without a window.
    background: Vec<String>,
    usage: HashMap<String, (f64, u64, f64)>,
    load: HashMap<u32, f64>,
    load_before: HashMap<u32, (u64, u64)>,
    loads_at: f64,
    habits: Habits,
    saved: Saved,
    kept: HashMap<String, keep::Kept>,
    memory_seen: HashMap<String, u64>,
    percent: Option<u64>,
    /// When the user was last away.
    away_until: f64,
    minute_at: f64,
    minute_was: Option<f64>,
    /// The time of the rules goes faster than that of the clock, in tests.
    pub hurry: f64,
}

const BREATH: f64 = 0.25;
const DOZE: f64 = 0.2;
/// After something was wrong.
const RETRY: f64 = 1.0;
const KEEP_WOKEN: f64 = 300.0;
const KEEP_TOUCHED: f64 = 60.0;
/// So little is open that nothing could be parked further.
const LEAST_CORES: usize = 2;
const LOW: u64 = 20;

impl<G: Ground> Engine<G> {
    /// `state` is the folder where what is learned stays.
    pub fn new(mut ground: G, settings: Settings, cores: Cores, slice: String, held: Held, state: &Path) -> Self {
        let clock = ground.clock();
        Self {
            habits: Habits::read(state.join("habits.json")),
            saved: Saved::read(state.join("saved.json"), clock),
            kept: HashMap::new(),
            memory_seen: HashMap::new(),
            percent: None,
            away_until: -NEVER,
            minute_at: NEVER,
            minute_was: None,
            ground,
            settings,
            cores,
            slice,
            held,
            entries: Entries::default(),
            look: Look::default(),
            blind: true,
            look_again: true,
            group_again: true,
            group_at: NEVER,
            apps: Vec::new(),
            tracks: HashMap::new(),
            holding: BTreeMap::new(),
            breaths: HashMap::new(),
            media: Media::new(),
            played: HashSet::new(),
            copied: None,
            battery: false,
            saver: false,
            covered: None,
            idle: None,
            looking: false,
            leaving: false,
            resting_until: 0.0,
            gasping_until: 0.0,
            patience: None,
            once: HashMap::new(),
            holds: BTreeMap::new(),
            watchers: HashMap::new(),
            tell_at: NEVER,
            background: Vec::new(),
            usage: HashMap::new(),
            load: HashMap::new(),
            load_before: HashMap::new(),
            loads_at: -1.0,
            hurry: 1.0,
        }
    }

    /// Lets go of whatever another helper left, before anything else.
    pub fn recover(&mut self) -> Result<Vec<String>> {
        // With the list lost, whatever is frozen among the apps was ours.
        if self.held.unreadable {
            for path in self.ground.units() {
                if let There::Is(inode) = self.ground.unit(&path) {
                    self.held.note(&path, inode, |e| (e.frozen, e.limited) = (true, true))?;
                }
            }
            if let There::Is(inode) = self.ground.unit(&self.slice.clone()) {
                self.held.note(&self.slice.clone(), inode, |e| e.limited = true)?;
            }
            self.held.unreadable = false;
        }
        let mut stuck = Vec::new();
        for (path, entry) in self.held.all() {
            let gone = match self.ground.unit(&path) {
                There::Is(inode) => inode != entry.inode,
                There::Gone => true,
                There::Unknown => {
                    self.try_later(&path, &entry);
                    stuck.push(path);
                    continue;
                }
            };
            if gone {
                self.held.forget(&path)?;
                continue;
            }
            if entry.frozen && self.ground.freeze(&path, entry.inode, false).is_ok() {
                self.held.cross_out(&path, |e| e.frozen = false)?;
            }
            if entry.limited && self.ground.limit(&path, entry.inode, &Limits::default()).is_ok() {
                self.held.cross_out(&path, |e| e.limited = false)?;
            }
            if let Some(left) = self.held.get(&path) {
                self.try_later(&path, &left);
                stuck.push(path);
            }
        }
        Ok(stuck)
    }

    /// What wouldn't be let go of is held by this helper from now on.
    fn try_later(&mut self, path: &str, entry: &Entry) {
        let limits = if entry.limited { unknown() } else { Limits::default() };
        let is = State { frozen: entry.frozen, limits };
        let failed = Some(("it is still held from before".into(), 0.0));
        self.holding.insert(path.to_owned(), Holding { inode: entry.inode, is, breathing: false, failed });
    }

    fn on(&self) -> bool {
        self.settings.is("on")
    }

    pub fn hear(&mut self, event: Event, now: f64) {
        match event {
            Event::Desktop => self.look_again = true,
            Event::Units => {
                let known: HashSet<String> = std::mem::take(&mut self.background).into_iter().collect();
                self.background = self.ground.units();
                for unit in self.background.clone() {
                    // Another start of an app that runs already only asks that one for a window.
                    if !known.is_empty()
                        && !known.contains(&unit)
                        && let Some(id) = apps::named_in(&unit)
                    {
                        self.touch(
                            |app, entry| app.class == id || entry.is_some_and(|entry| entry == id),
                            KEEP_TOUCHED / 4.0,
                            now,
                        );
                    }
                }
                self.group_at = self.group_at.min(now + 0.2);
            }
            Event::Urgent(address) => {
                let address = address.trim_start_matches("0x").to_owned();
                self.touch(
                    |app, _| app.windows.iter().any(|w| w.address.trim_start_matches("0x") == address),
                    KEEP_TOUCHED,
                    now,
                );
            }
            Event::Media(media) => {
                for app in &self.apps {
                    let does = |media: &Media| {
                        app.units.iter().filter_map(|unit| media.get(unit)).flatten().copied().collect::<BTreeSet<_>>()
                    };
                    let (before, after) = (does(&self.media), does(&media));
                    if after.contains("sound") {
                        self.played.insert(app.key.clone());
                    }
                    if before != after
                        && let Some(track) = self.tracks.get_mut(&app.key)
                    {
                        track.poke();
                    }
                }
                self.media = media;
            }
            Event::Copied => self.copied = self.active().map(|app| app.key.clone()),
            Event::Idle(idle) => {
                if !idle && self.idle.is_some() {
                    self.away_until = now * self.hurry;
                }
                self.idle = idle.then_some(now * self.hurry - self.settings.number("idleAfter"));
                self.look_again = true;
            }
            Event::Power { battery, saver } => {
                (self.battery, self.saver) = (battery, saver);
                self.reading_now();
            }
            Event::Settings => self.settings = self.settings.again(),
            Event::Leaving(done) => {
                self.leaving = done.is_some();
                if let Some(done) = done {
                    self.settle(now);
                    let _ = done.send(());
                }
            }
            Event::Asked { from, what, answer } => self.asked(from, &what, answer, now),
            Event::Gone(from) => {
                self.watchers.remove(&from);
                self.holds.remove(&from);
            }
            Event::Stop => {}
        }
    }

    fn active(&self) -> Option<&App> {
        self.apps.iter().find(|app| self.in_use(app))
    }

    fn in_use(&self, app: &App) -> bool {
        !self.look.active.is_empty() && app.windows.iter().any(|window| window.address == self.look.active)
    }

    /// Wakes what is asked for now, by someone who isn't looking at it yet.
    fn touch(&mut self, which: impl Fn(&App, Option<&str>) -> bool, keep: f64, now: f64) {
        let until = now * self.hurry + keep;
        for app in &self.apps {
            let entry = self.entries.find(&app.class).map(|entry| entry.id);
            if which(app, entry.as_deref())
                && let Some(track) = self.tracks.get_mut(&app.key)
            {
                track.by_hand = ByHand::No;
                track.kept_until = track.kept_until.max(until);
            }
        }
    }

    fn rule(&self, app: &App) -> Rule {
        let once = self.once.get(&app.key).map_or(Rule::default(), |rule| Rule::read(&Value::Object(rule.clone())));
        self.settings.rule(self.settings.name_of(app)).under(once)
    }

    /// Its own rule counts more than the list.
    fn always_full(&self, app: &App) -> bool {
        match self.rule(app).hidden {
            Some(hidden) => hidden == Hidden { slow: false, pause: false },
            None => self.listed("full", app),
        }
    }

    fn listed(&self, list: &str, app: &App) -> bool {
        app.windows.iter().any(|window| self.settings.lists(list, &window.class))
            || !app.id.is_empty() && self.settings.lists(list, &app.id)
    }

    /// Finds out where every app should be, puts it there, and answers when to come again.
    pub fn settle(&mut self, now: f64) -> f64 {
        let mut again = NEVER;
        if std::mem::take(&mut self.look_again) || self.blind {
            match self.ground.look() {
                Ok(look) => {
                    let ids = |look: &Look| {
                        look.windows
                            .iter()
                            .map(|w| (w.address.clone(), w.class.clone(), w.pid))
                            .collect::<BTreeSet<_>>()
                    };
                    self.group_again |= self.blind || ids(&look) != ids(&self.look);
                    if self.blind {
                        self.patience = self.ground.patience();
                    }
                    self.blind = false;
                    if look.doubted && !self.look.doubted {
                        // It was taken for hung, so it breathes deeper for a while.
                        self.gasping_until = now + 600.0;
                        let until = now * self.hurry + 10.0;
                        for track in self.tracks.values_mut().filter(|track| track.level == Level::Paused) {
                            track.kept_until = until;
                        }
                    }
                    self.look = look;
                    if self.covered.is_some() && !self.look.covered {
                        self.away_until = now * self.hurry;
                    }
                    self.covered = if self.look.covered { self.covered.or(Some(now * self.hurry)) } else { None };
                }
                Err(_) => {
                    // Nobody can say what is on screen, so everything might be.
                    self.blind = true;
                    again = now + 0.5;
                }
            }
        }
        if now >= self.group_at {
            (self.group_again, self.group_at) = (true, NEVER);
        }
        if self.group_again && !self.blind {
            self.group_again = false;
            let processes = self.ground.processes();
            self.apps = apps::group(&self.look.windows, &processes, &self.slice);
            for app in &mut self.apps {
                app.id = self.entries.find(&app.class).map(|entry| entry.id).unwrap_or_default();
            }
            self.background = self.ground.units();
            let keys: HashSet<&String> = self.apps.iter().map(|app| &app.key).collect();
            self.tracks.retain(|key, _| keys.contains(key));
            self.breaths.retain(|key, _| keys.contains(key));
            self.kept.retain(|key, _| keys.contains(key));
            self.once.retain(|key, _| keys.contains(key));
            self.played.retain(|key| keys.contains(key));
            self.usage.retain(|key, _| keys.contains(key) || key.starts_with("unit "));
            if self.copied.as_ref().is_some_and(|key| !keys.contains(key)) {
                self.copied = None;
            }
        } else {
            for app in &mut self.apps {
                for window in &mut app.windows {
                    if let Some(new) = self.look.windows.iter().find(|new| new.address == window.address) {
                        window.clone_from(new);
                    }
                }
            }
        }
        again = again.min(self.group_at).min(self.levels(now));
        let wanted = self.wanted();
        again = again.min(self.apply(&wanted, now));
        again = again.min(self.breathe(now)).min(self.minute(now));
        again.min(self.publish(now))
    }

    fn moment(&self, now: f64) -> Moment {
        let battery = self.battery || self.saver;
        let fast = now * self.hurry;
        Moment { now: fast, battery, covered: self.covered, idle: self.idle, looking: self.looking }
    }

    fn levels(&mut self, now: f64) -> f64 {
        let moment = self.moment(now);
        if self.blind || !self.on() || self.leaving || moment.now < self.resting_until {
            for track in self.tracks.values_mut() {
                let hand = track.by_hand;
                *track = Track::off(if self.leaving { hand } else { ByHand::No });
            }
            let waits = self.on() && self.resting_until.is_finite() && moment.now < self.resting_until;
            return if waits { self.resting_until / self.hurry } else { NEVER };
        }
        let mut again = NEVER;
        for at in 0..self.apps.len() {
            let app = self.apps[at].clone();
            let about = About {
                holdable: app.can_be_held(),
                shown: app.shown(),
                in_use: self.in_use(&app),
                hidden: self.rule(&app).hidden,
                listed: self.listed("full", &app),
                wait: self.wait_for(&app).0,
            };
            let mut track = self.tracks.remove(&app.key).unwrap_or_default();
            if app.shared {
                track.by_hand = ByHand::No;
            }
            let before = track.clone();
            let (ground, settings, media) = (&mut self.ground, &self.settings, &self.media);
            let copied = self.copied.as_deref();
            let next = track.step(&about, settings, &moment, |thorough| {
                ground.check(&app, settings, media, copied, thorough, moment.now)
            });
            again = again.min(next);
            self.tracks.insert(app.key.clone(), track);
            self.learn(&app, &before, now);
        }
        again / self.hurry
    }

    fn parked(&self) -> BTreeSet<u32> {
        if !self.on() {
            return BTreeSet::new();
        }
        let mut out = parse_list(&self.settings.parked());
        let quiet = self.settings.text("cores") == "quiet" || self.settings.is("parkOnBattery") && self.battery;
        if quiet && self.cores.mixed() {
            out.extend(self.cores.named("fast").unwrap_or_default());
        }
        out.retain(|cpu| self.cores.all.iter().any(|core| core.threads.contains(cpu)));
        // Whatever is chosen, and on whichever computer it was, something stays open.
        let open = |out: &BTreeSet<u32>| {
            self.cores.all.iter().filter(|core| core.threads.iter().any(|t| !out.contains(t))).count()
        };
        for core in self.cores.all.iter().rev() {
            if open(&out) >= LEAST_CORES.min(self.cores.all.len()) {
                break;
            }
            out.retain(|cpu| !core.threads.contains(cpu));
        }
        out
    }

    /// The hold there is, and whether an app is the one it is for.
    fn hold(&self) -> Option<&Hold> {
        self.holds.values().next()
    }

    fn holds_for(&self, hold: &Hold, app: &App) -> bool {
        !hold.app.is_empty()
            && app.windows.iter().any(|w| w.address == hold.app || w.pid.to_string() == hold.app || w.class == hold.app)
    }

    fn wanted(&self) -> BTreeMap<String, State> {
        let mut out: BTreeMap<String, State> = BTreeMap::new();
        if self.leaving {
            return out;
        }
        let every = self.cores.threads(|_| true);
        let slow = if self.cores.mixed() { self.cores.named("slow").unwrap_or_default() } else { every.clone() };
        let focus = self.on() && self.settings.text("cores") == "focus";
        let hold = self.hold().cloned();
        for app in self.apps.iter().filter(|app| app.can_be_held()) {
            let level = self.tracks.get(&app.key).map_or(Level::Full, |track| track.level);
            let rule = if self.on() { self.rule(app) } else { Rule::default() };
            let full = self.always_full(app);
            let mine = hold.as_ref().is_some_and(|hold| self.holds_for(hold, app));
            let mut cores = every.clone();
            let mut limits = Limits::default();
            if focus && !full && !self.in_use(app) {
                cores.clone_from(&slow);
            }
            if mine {
                limits.weight = Some(500);
                limits.kept_memory = Some(4 << 30);
                cores.clone_from(&every);
            } else if hold.is_some() && !full {
                cores.clone_from(&slow);
                limits.weight = Some(LOW);
            }
            // The user's own word for this app counts more than either.
            if let Some(own) = rule.cores.as_deref().and_then(|own| self.cores.named(own)) {
                let own = &own & &every;
                cores = if own.is_empty() { every.clone() } else { own };
            }
            match rule.priority.as_deref() {
                Some("low") => limits.weight = Some(30),
                Some("high") => limits.weight = Some(300),
                _ => {}
            }
            limits.processor = rule.processor.map(|percent| percent * every.len() as u64);
            limits.memory = rule.memory;
            if level != Level::Full {
                let both = &cores & &slow;
                if !both.is_empty() {
                    cores = both;
                }
                limits.weight = Some(limits.weight.map_or(LOW, |weight| weight.min(LOW)));
            }
            limits.cores = (cores != every).then_some(cores);
            let state = State { frozen: level == Level::Paused, limits };
            if state != State::default() {
                out.extend(app.units.iter().map(|unit| (unit.clone(), state.clone())));
            }
        }
        if (focus || hold.is_some()) && self.cores.mixed() {
            // What runs without a window makes way as well.
            let known: HashSet<&String> = self.apps.iter().flat_map(|app| &app.units).collect();
            for unit in self.background.iter().filter(|unit| !known.contains(unit)) {
                let id = apps::named_in(unit).unwrap_or_default();
                if !self.settings.lists("full", &id) {
                    out.insert(
                        unit.clone(),
                        State { frozen: false, limits: Limits { cores: Some(slow.clone()), ..Limits::default() } },
                    );
                }
            }
        }
        let parked = self.parked();
        if !parked.is_empty() {
            let limits = Limits { cores: Some(&every - &parked), ..Limits::default() };
            out.insert(self.slice.clone(), State { frozen: false, limits });
        }
        out
    }

    /// Waking comes first, freezing last.
    fn apply(&mut self, wanted: &BTreeMap<String, State>, now: f64) -> f64 {
        let nothing = State::default();
        let mut again = NEVER;
        for path in self.holding.keys().cloned().collect::<Vec<_>>() {
            let gone = match self.ground.unit(&path) {
                There::Is(inode) => inode != self.holding[&path].inode,
                There::Gone => true,
                There::Unknown => false,
            };
            if gone {
                self.holding.remove(&path);
                let _ = self.held.forget(&path);
            }
        }
        let paths: BTreeSet<String> = self.holding.keys().chain(wanted.keys()).cloned().collect();
        for path in &paths {
            let want = wanted.get(path).unwrap_or(&nothing);
            let Some(holding) = self.holding.get_mut(path).filter(|holding| holding.is.frozen && !want.frozen) else {
                continue;
            };
            match self.ground.freeze(path, holding.inode, false) {
                Ok(()) => {
                    (holding.is.frozen, holding.breathing, holding.failed) = (false, false, None);
                    if self.held.cross_out(path, |e| e.frozen = false).is_err() {
                        again = again.min(now + RETRY);
                    }
                }
                Err(problem) => {
                    holding.failed = Some((format!("{problem:#}"), now + RETRY));
                    again = again.min(now + RETRY);
                }
            }
        }
        for path in &paths {
            let want = wanted.get(path).unwrap_or(&nothing);
            let mut holding = match self.holding.get(path) {
                Some(holding) => holding.clone(),
                None => match self.ground.unit(path) {
                    There::Is(inode) => Holding { inode, ..Holding::default() },
                    _ => continue,
                },
            };
            if holding.failed.as_ref().is_some_and(|(_, at)| now < *at) {
                again = again.min(holding.failed.as_ref().map_or(NEVER, |(_, at)| *at));
                continue;
            }
            let came = self.bring(path, &mut holding, want);
            holding.failed = came.err().map(|problem| (format!("{problem:#}"), now + RETRY * 5.0));
            if holding.failed.is_some() {
                again = again.min(now + RETRY * 5.0);
            }
            if holding.is == nothing && holding.failed.is_none() {
                self.holding.remove(path);
            } else {
                self.holding.insert(path.clone(), holding);
            }
        }
        again
    }

    fn bring(&mut self, path: &str, holding: &mut Holding, want: &State) -> Result<()> {
        if holding.is.limits != want.limits {
            let none = Limits::default();
            if want.limits != none {
                self.held.note(path, holding.inode, |e| e.limited = true)?;
            }
            // Refused, it may still have been taken, so nobody knows until it goes through.
            let before = std::mem::replace(&mut holding.is.limits, unknown());
            if let Err(problem) = self.ground.limit(path, holding.inode, &want.limits) {
                if before == none && self.ground.limit(path, holding.inode, &none).is_ok() {
                    holding.is.limits = none;
                    self.held.cross_out(path, |e| e.limited = false)?;
                }
                return Err(problem);
            }
            holding.is.limits.clone_from(&want.limits);
            if want.limits == none {
                self.held.cross_out(path, |e| e.limited = false)?;
            }
        }
        if want.frozen && !holding.is.frozen {
            self.held.note(path, holding.inode, |e| e.frozen = true)?;
            if let Err(problem) = self.ground.freeze(path, holding.inode, true) {
                // It may have been taken all the same.
                if self.ground.freeze(path, holding.inode, false).is_ok() {
                    let _ = self.held.cross_out(path, |e| e.frozen = false);
                } else {
                    holding.is.frozen = true;
                }
                return Err(problem);
            }
            holding.is.frozen = true;
        }
        Ok(())
    }

    /// Lets what is paused run for a moment now and then, so that it answers Hyprland and
    /// those it is connected to, and a messenger hears of its messages.
    fn breathe(&mut self, now: f64) -> f64 {
        let mut again = NEVER;
        for at in 0..self.apps.len() {
            let app = &self.apps[at];
            if self.tracks.get(&app.key).is_none_or(|track| track.level != Level::Paused) {
                self.breaths.remove(&app.key);
                continue;
            }
            let units: Vec<(String, u64)> = app
                .units
                .iter()
                .filter_map(|unit| self.holding.get(unit).filter(|h| h.is.frozen).map(|h| (unit.clone(), h.inode)))
                .collect();
            if units.is_empty() {
                continue;
            }
            let by_hand = self.tracks[&app.key].by_hand != ByHand::No;
            let messenger = !by_hand && self.settings.is("messages") && self.listed("messengers", app);
            let deep = if now < self.gasping_until { 2.0 } else { 1.0 };
            let length = if messenger { DOZE } else { BREATH * deep };
            let key = app.key.clone();
            let breath = self.breaths.entry(key.clone()).or_insert_with(|| Breath {
                since: now,
                next: now,
                ..Breath::default()
            });
            let gap = if messenger { 1.0 } else { gap(self.patience, now - breath.since) / deep };
            if breath.next <= now && breath.until.is_none() && breath.since == now {
                breath.next = now + gap;
            }
            match breath.until {
                Some(until) if now >= until => {
                    let used: u64 = units.iter().map(|(unit, _)| self.ground.used(unit)).sum();
                    let spent = used.saturating_sub(breath.used) as f64 / 1e6;
                    let took = now - breath.began;
                    // One that is getting something in may finish, for up to two seconds.
                    if messenger && spent > DOZE * 0.3 && took < 1.9 {
                        breath.used = used;
                        breath.until = Some(now + DOZE);
                    } else {
                        breath.until = None;
                        // One that is always at it doesn't get more than a third of the time.
                        breath.next = now + gap.max(if messenger { took * 2.0 } else { 0.0 });
                        for (unit, inode) in units {
                            let came = self.ground.freeze(&unit, inode, true);
                            if let Some(holding) = self.holding.get_mut(&unit) {
                                holding.breathing = came.is_err();
                            }
                        }
                    }
                }
                None if now >= breath.next => {
                    (breath.began, breath.until) = (now, Some(now + length));
                    breath.used = units.iter().map(|(unit, _)| self.ground.used(unit)).sum();
                    for (unit, inode) in units {
                        let came = self.ground.freeze(&unit, inode, false);
                        if let Some(holding) = self.holding.get_mut(&unit) {
                            holding.breathing = came.is_ok();
                        }
                    }
                }
                _ => {}
            }
            let breath = &self.breaths[&key];
            again = again.min(breath.until.unwrap_or(breath.next));
        }
        again
    }

    pub fn anything_held(&self) -> bool {
        self.holding.values().any(|holding| holding.is.frozen)
    }

    /// Lets go of everything, for good.
    pub fn let_go(&mut self, now: f64) -> bool {
        self.leaving = true;
        self.levels(now);
        self.write_down();
        for _ in 0..5 {
            for holding in self.holding.values_mut() {
                holding.failed = None;
            }
            self.apply(&BTreeMap::new(), now);
            if self.holding.is_empty() {
                return true;
            }
        }
        false
    }
}

/// Limits nobody knows are not like any that could be wanted.
fn unknown() -> Limits {
    Limits { weight: Some(0), ..Limits::default() }
}

/// How long a paused app is left between two breaths: longer the longer it is paused, but
/// never as long as it takes Hyprland to think it hangs.
fn gap(patience: Option<f64>, paused: f64) -> f64 {
    let longer = (3.5 + paused / 60.0).min(30.0);
    patience.map_or(longer, |patience| longer.min((patience - 1.0).max(1.0)))
}
