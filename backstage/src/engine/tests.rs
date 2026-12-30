//! The engine on a computer that isn't there: units that can fail, vanish and come back, a
//! desktop that can be anything, and time that goes as fast as it is told to.

use super::*;
use crate::apps::tests::window;
use crate::cores::Core;
use crate::entries::{Entries, Entry};
use crate::habits::Habit;
use crate::level::Busy;
use crate::power::Reading;
use crate::procs::tests::process;
use crate::procs::{Process, Processes};
use crate::settings::tests::settings;
use std::cell::RefCell;
use std::rc::Rc;
use std::sync::mpsc::{Receiver, channel};

#[derive(Debug, Clone, Default)]
struct FakeUnit {
    inode: u64,
    frozen: bool,
    limits: Limits,
    used: u64,
    memory: u64,
}

#[derive(Default)]
struct Fake {
    look: Look,
    blind: bool,
    processes: HashMap<u32, Process>,
    units: BTreeMap<String, FakeUnit>,
    inodes: u64,
    busy: HashMap<String, Vec<Busy>>,
    checks: usize,
    wont_thaw: HashSet<String>,
    wont_freeze: HashSet<String>,
    wont_limit: HashSet<String>,
    unknown: HashSet<String>,
    patience: Option<f64>,
    went: Vec<String>,
    stopped: Vec<String>,
    told: Vec<String>,
    short: bool,
    starved: HashSet<String>,
    clock: u64,
    percent: Option<u64>,
}

type Shared = Rc<RefCell<Fake>>;

impl Ground for Shared {
    fn look(&mut self) -> Result<Look> {
        if self.borrow().blind { bail!("no answer") } else { Ok(self.borrow().look.clone()) }
    }
    fn processes(&mut self) -> Processes {
        Processes(self.borrow().processes.clone())
    }
    fn units(&mut self) -> Vec<String> {
        self.borrow().units.keys().filter(|path| *path != "app").cloned().collect()
    }
    fn unit(&mut self, path: &str) -> There {
        let fake = self.borrow();
        if fake.unknown.contains(path) {
            return There::Unknown;
        }
        fake.units.get(path).map_or(There::Gone, |unit| There::Is(unit.inode))
    }
    fn freeze(&mut self, path: &str, inode: u64, on: bool) -> Result<()> {
        let mut fake = self.borrow_mut();
        let refuses = if on { fake.wont_freeze.contains(path) } else { fake.wont_thaw.contains(path) };
        let unit = fake.units.get_mut(path).context("gone")?;
        if unit.inode != inode {
            bail!("another one");
        }
        if refuses {
            bail!("it would not");
        }
        unit.frozen = on;
        Ok(())
    }
    fn limit(&mut self, path: &str, inode: u64, limits: &Limits) -> Result<()> {
        let mut fake = self.borrow_mut();
        let refuses = fake.wont_limit.contains(path);
        let unit = fake.units.get_mut(path).context("gone")?;
        if unit.inode != inode || refuses {
            bail!("it would not");
        }
        unit.limits.clone_from(limits);
        Ok(())
    }
    fn used(&mut self, path: &str) -> u64 {
        self.borrow().units.get(path).map_or(0, |unit| unit.used)
    }
    fn memory(&mut self, path: &str) -> u64 {
        self.borrow().units.get(path).map_or(0, |unit| unit.memory)
    }
    fn starved(&mut self, path: &str) -> f64 {
        if self.borrow().starved.contains(path) { 60.0 } else { 0.0 }
    }
    fn reclaim(&mut self, path: &str, bytes: u64) {
        if let Some(unit) = self.borrow_mut().units.get_mut(path) {
            unit.memory = unit.memory.saturating_sub(bytes);
        }
    }
    fn clock(&mut self) -> u64 {
        self.borrow().clock
    }
    fn reading(&mut self) -> Reading {
        Reading { draws: Some(18.0), percent: self.borrow().percent, ..Reading::default() }
    }
    fn loads(&mut self) -> HashMap<u32, (u64, u64)> {
        HashMap::new()
    }
    fn short(&mut self) -> bool {
        self.borrow().short
    }
    fn all_memory(&mut self) -> u64 {
        16 << 30
    }
    fn check(&mut self, app: &App, _: &Settings, media: &Media, copied: Option<&str>, _: bool, _: f64) -> Vec<Busy> {
        let mut fake = self.borrow_mut();
        fake.checks += 1;
        let mut out = fake.busy.get(&app.class).cloned().unwrap_or_default();
        let sound = app.units.iter().any(|unit| media.contains_key(unit));
        out.extend(sound.then(|| Busy { why: "sound".into(), full: true }));
        out.extend(app.shared.then(|| Busy { why: "shared".into(), full: true }));
        out.extend((copied == Some(&app.key)).then(|| Busy { why: "copied".into(), full: false }));
        out
    }
    fn patience(&mut self) -> Option<f64> {
        self.borrow().patience
    }
    fn go_to(&mut self, address: &str) -> Result<()> {
        self.borrow_mut().went.push(address.into());
        Ok(())
    }
    fn stop(&mut self, unit: &str) -> Result<()> {
        self.borrow_mut().stopped.push(unit.into());
        Ok(())
    }
    fn tell(&mut self, title: &str, _: &str, _: &str, _: &[&str]) {
        self.borrow_mut().told.push(title.into());
    }
}

/// Eight threads: four fast ones, two to a core, and four slower ones.
fn eight() -> Cores {
    let core = |id: u32, threads: &[u32], fast: bool| Core { id, threads: threads.iter().copied().collect(), fast };
    let all = vec![
        core(0, &[0, 1], true),
        core(1, &[2, 3], true),
        core(2, &[4], false),
        core(3, &[5], false),
        core(4, &[6], false),
        core(5, &[7], false),
    ];
    Cores { all, by_cache: false }
}

struct Desk {
    engine: Engine<Shared>,
    fake: Shared,
    now: f64,
    dir: tempfile::TempDir,
}

fn path(name: &str) -> String {
    format!("app/app-Hyprland-{name}-1.scope")
}

fn desk(own: Value) -> Desk {
    let dir = tempfile::tempdir().unwrap();
    let mut settings = settings(own);
    settings.file = dir.path().join("backstage.json");
    let fake: Shared = Rc::new(RefCell::new(Fake { patience: Some(4.5), clock: 1_800_000_000, ..Fake::default() }));
    fake.borrow_mut().processes.insert(1, process(0, "systemd", ""));
    let held = Held::open(dir.path().join("held.json")).unwrap();
    let engine = Engine::new(fake.clone(), settings, eight(), "app".into(), held, dir.path());
    let mut desk = Desk { engine, fake, now: 0.0, dir };
    desk.unit("app");
    desk
}

impl Desk {
    fn unit(&mut self, path: &str) {
        let mut fake = self.fake.borrow_mut();
        fake.inodes += 1;
        let inode = fake.inodes;
        fake.units.insert(path.into(), FakeUnit { inode, memory: 1 << 30, ..FakeUnit::default() });
    }

    /// An app with one window, whose class is its name.
    fn app(&mut self, name: &str, pid: u32, workspace: &str) -> &mut Self {
        self.unit(&path(name));
        self.fake.borrow_mut().processes.insert(pid, process(1, name, &path(name)));
        let mut new = window(&format!("0x{pid}"), name, pid, false);
        new.workspace = workspace.into();
        self.fake.borrow_mut().look.windows.push(new);
        self.show("1")
    }

    /// Goes to a workspace, and to the first window there.
    fn show(&mut self, workspace: &str) -> &mut Self {
        let mut fake = self.fake.borrow_mut();
        for window in &mut fake.look.windows {
            window.shown = window.workspace == workspace;
        }
        fake.look.active = fake.look.windows.iter().find(|w| w.shown).map(|w| w.address.clone()).unwrap_or_default();
        drop(fake);
        self.engine.hear(Event::Desktop, self.now);
        self.settle();
        self
    }

    fn settle(&mut self) -> f64 {
        let next = self.engine.settle(self.now);
        let e = &self.engine;
        assert!(
            next > self.now,
            "at {} it wants to go on at {next}, forever: {:?} {:?} {:?}",
            self.now,
            e.tracks,
            e.breaths,
            e.holding
        );
        next
    }

    /// Lets time pass as the helper would live it.
    fn wait(&mut self, seconds: f64) -> &mut Self {
        let end = self.now + seconds;
        loop {
            let next = self.settle();
            if next > end {
                self.now = end;
                return self;
            }
            self.now = next;
        }
    }

    fn level(&self, name: &str) -> Level {
        let app = self.engine.apps.iter().find(|app| app.units.contains(&path(name)));
        app.and_then(|app| self.engine.tracks.get(&app.key)).map_or(Level::Full, |track| track.level)
    }

    fn why(&self, name: &str) -> String {
        let app = self.engine.apps.iter().find(|app| app.units.contains(&path(name))).unwrap();
        self.engine.tracks[&app.key].why.clone()
    }

    fn frozen(&self, name: &str) -> bool {
        self.fake.borrow().units.get(&path(name)).is_some_and(|unit| unit.frozen)
    }

    fn limits(&self, name: &str) -> Limits {
        self.fake.borrow().units[&path(name)].limits.clone()
    }

    fn cores(&self, name: &str) -> String {
        self.limits(name).cores.map_or("any".into(), |cores| write_list(&cores))
    }

    fn act(&mut self, words: &str) -> Result<Value> {
        let words: Vec<String> = words.split(' ').map(str::to_owned).collect();
        let came = self.engine.act(&words, self.now);
        self.settle();
        came
    }

    fn hear(&mut self, event: Event) -> &mut Self {
        self.engine.hear(event, self.now);
        self.settle();
        self
    }

    fn sound(&mut self, name: Option<&str>) -> &mut Self {
        self.hear(Event::Media(name.map(|name| (path(name), BTreeSet::from(["sound"]))).into_iter().collect()))
    }

    fn recorded(&self) -> Vec<String> {
        let text = std::fs::read_to_string(self.dir.path().join("held.json")).unwrap_or("{}".into());
        serde_json::from_str::<Value>(&text).unwrap().as_object().unwrap().keys().cloned().collect()
    }

    /// Another helper, after this one was killed on the spot.
    fn killed(mut self) -> Self {
        let held = Held::open(self.dir.path().join("held.json")).unwrap();
        let settings = self.engine.settings.again();
        self.engine = Engine::new(self.fake.clone(), settings, eight(), "app".into(), held, self.dir.path());
        self
    }

    /// The longest it goes without a breath, and how much of the time it runs.
    fn breaths(&mut self, name: &str, seconds: f64) -> (f64, f64) {
        let (end, start) = (self.now + seconds, self.now);
        let (mut longest, mut since, mut ran) = (0.0_f64, self.now, 0.0);
        while self.now < end {
            let was = self.frozen(name);
            let next = self.settle().min(end);
            if self.frozen(name) {
                if !was {
                    since = self.now;
                }
                longest = longest.max(next - since);
            } else {
                ran += next - self.now;
            }
            self.now = next;
        }
        (longest, ran / (end - start))
    }

    fn all_free(&self) -> bool {
        self.fake.borrow().units.values().all(|unit| !unit.frozen && unit.limits == Limits::default())
    }
}

fn pausing() -> Value {
    json!({ "plugged": "slow-pause", "learn": false })
}

#[test]
fn a_hidden_app_is_slowed_then_paused_and_back_on_screen() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(9.0);
    assert_eq!(desk.level("web"), Level::Full);
    desk.wait(2.0);
    assert_eq!(
        (desk.level("web"), desk.cores("web").as_str(), desk.limits("web").weight),
        (Level::Slowed, "4-7", Some(20))
    );
    assert!(!desk.frozen("web"));
    desk.wait(290.0);
    assert!(desk.frozen("web") && !desk.frozen("files"));
    desk.show("2");
    assert!(!desk.frozen("web"));
    assert_eq!(desk.limits("web"), Limits::default());
    assert!(desk.recorded().is_empty());
}

#[test]
fn as_it_comes_nothing_is_ever_paused_while_plugged_in() {
    let mut desk = desk(json!({}));
    desk.app("files", 10, "1").app("web", 20, "2").wait(36000.0);
    assert_eq!(desk.level("web"), Level::Slowed);
    desk.hear(Event::Power { battery: true, saver: false }).wait(1.0);
    assert_eq!(desk.level("web"), Level::Paused);
    desk.hear(Event::Power { battery: false, saver: false }).wait(1.0);
    assert_eq!(desk.level("web"), Level::Slowed);
    desk.hear(Event::Power { battery: false, saver: true }).wait(1.0);
    assert_eq!(desk.level("web"), Level::Paused);
}

#[test]
fn a_paused_app_breathes_before_hyprland_asks_about_it() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(5.0).act("now web").unwrap();
    assert!(desk.frozen("web"));
    let (longest, ran) = desk.breaths("web", 600.0);
    assert!(longest <= 3.6 && ran < 0.08, "{longest} {ran}");
    // Where it never asks, the breaths get rarer.
    desk.fake.borrow_mut().patience = None;
    desk.fake.borrow_mut().blind = true;
    desk.show("1");
    desk.fake.borrow_mut().blind = false;
    desk.wait(1.0).act("now web").unwrap();
    desk.wait(3600.0);
    let (longest, _) = desk.breaths("web", 120.0);
    assert!(longest > 25.0, "{longest}");
}

#[test]
fn taken_for_hung_everything_wakes_and_breathes_deeper() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    assert!(desk.frozen("web"));
    desk.fake.borrow_mut().look.doubted = true;
    desk.show("1");
    assert!(!desk.frozen("web"));
    desk.fake.borrow_mut().look.doubted = false;
    desk.show("1").wait(20.0);
    assert_eq!(desk.level("web"), Level::Paused);
    let (longest, _) = desk.breaths("web", 60.0);
    assert!(longest < 2.0, "{longest}");
}

#[test]
fn what_is_listed_or_on_screen_is_never_paused() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("steam", 20, "2").app("1password", 30, "3").wait(9999.0);
    assert!(!desk.frozen("files") && !desk.frozen("steam") && !desk.frozen("1password"));
    assert_eq!((desk.why("files").as_str(), desk.why("steam").as_str()), ("shown", "full"));
}

#[test]
fn resting_and_off_let_go_of_everything() {
    for (stop, start) in [("off", "on"), ("pause", "resume"), ("pause 60", "resume")] {
        let mut desk = desk(pausing());
        desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
        desk.act(stop).unwrap();
        assert!(desk.all_free(), "{stop}");
        desk.wait(500.0);
        assert!(desk.all_free(), "{stop}");
        desk.act(start).unwrap();
        desk.wait(400.0);
        assert!(desk.frozen("web"), "{start}");
    }
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").act("pause 60").unwrap();
    desk.wait(3500.0);
    assert!(!desk.frozen("web"));
    desk.wait(500.0);
    assert!(desk.frozen("web"));
    assert!(desk.act("pause 0").is_err() && desk.act("pause long").is_err());
}

#[test]
fn off_takes_limits_and_parked_cores_along() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1");
    desk.act("limit files --cores slow --processor 50%").unwrap();
    desk.act("park fast").unwrap();
    assert_eq!((desk.cores("files").as_str(), desk.limits("files").processor), ("4-7", Some(400)));
    assert_eq!(desk.fake.borrow().units["app"].limits.cores, Some(BTreeSet::from([4, 5, 6, 7])));
    desk.act("off").unwrap();
    assert!(desk.all_free());
    desk.act("on").unwrap();
    assert_eq!(desk.cores("files"), "4-7");
    assert!(!desk.all_free());
}

#[test]
fn full_and_allow_change_what_is_kept() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.act("full web").unwrap();
    assert!(!desk.frozen("web"));
    desk.act("allow web").unwrap();
    assert!(desk.frozen("web"));
    desk.app("steam", 30, "2").wait(400.0);
    assert!(!desk.frozen("steam"));
    desk.act("allow steam").unwrap();
    assert!(desk.frozen("steam"));
}

#[test]
fn an_app_without_its_windows_is_let_go() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.fake.borrow_mut().look.windows.retain(|window| window.class != "web");
    desk.show("1");
    assert!(desk.all_free() && desk.recorded().is_empty());
}

#[test]
fn what_was_copied_can_still_be_pasted() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").show("2").hear(Event::Copied).show("1").wait(9999.0);
    assert_eq!((desk.level("web"), desk.why("web").as_str()), (Level::Slowed, "copied"));
    desk.hear(Event::Copied).wait(400.0);
    assert_eq!(desk.level("web"), Level::Paused);
}

#[test]
fn a_sound_in_a_breath_wakes_it() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.sound(Some("web"));
    assert!(!desk.frozen("web"));
    assert_eq!((desk.level("web"), desk.why("web").as_str()), (Level::Full, "sound"));
    desk.sound(None).wait(5.0);
    assert!(!desk.frozen("web"), "the next song is about to begin");
    desk.wait(60.0);
    assert!(desk.frozen("web"));
    desk.act("media").unwrap();
    assert!(!desk.frozen("web"), "the play key did nothing");
}

#[test]
fn the_helpers_end_leaves_nothing_behind() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0).act("park 0-1").unwrap();
    assert!(desk.engine.let_go(desk.now));
    assert!(desk.all_free() && desk.recorded().is_empty());
}

#[test]
fn sleep_and_shutdown_wait_until_everything_runs() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    let (done, wait) = channel();
    desk.engine.hear(Event::Leaving(Some(done)), desk.now);
    assert!(wait.try_recv().is_ok() && desk.all_free());
    desk.wait(100.0);
    assert!(desk.all_free());
    desk.hear(Event::Leaving(None)).wait(400.0);
    assert!(desk.frozen("web"));
}

#[test]
fn blind_everything_runs() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.fake.borrow_mut().blind = true;
    desk.engine.hear(Event::Desktop, desk.now);
    let next = desk.settle();
    assert!(!desk.frozen("web") && next <= desk.now + 0.5);
    desk.wait(5000.0);
    assert!(!desk.frozen("web"));
    // Asked by hand, it still doesn't know what is on screen.
    let _ = desk.act("now web");
    assert!(!desk.frozen("web"));
    desk.fake.borrow_mut().blind = false;
    desk.wait(400.0);
    assert!(desk.frozen("web"));
}

#[test]
fn nothing_is_paused_that_cannot_be_written_down() {
    let mut desk = desk(json!({ "plugged": "pause", "learn": false }));
    desk.app("files", 10, "1").app("web", 20, "2");
    desk.engine.held = Held::open(desk.dir.path().join("no/such/held.json")).unwrap();
    desk.wait(1000.0);
    assert!(!desk.frozen("web"));
    assert!(desk.act("status").unwrap()["apps"][1]["problem"].is_string());
}

#[test]
fn one_that_will_not_wake_stays_on_the_list_and_is_tried_again() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.fake.borrow_mut().wont_thaw.insert(path("web"));
    desk.show("2").wait(3.0);
    assert!(desk.frozen("web") && desk.recorded() == [path("web")]);
    assert!(desk.act("status").unwrap()["apps"][1]["problem"].is_string());
    desk.fake.borrow_mut().wont_thaw.clear();
    desk.wait(3.0);
    assert!(!desk.frozen("web") && desk.recorded().is_empty());
}

#[test]
fn a_unit_that_came_back_under_the_same_name_is_another_one() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    // It ends and starts again, and nobody said so.
    desk.unit(&path("web"));
    desk.settle();
    desk.show("2");
    assert!(desk.all_free() && desk.recorded().is_empty());
    desk.show("1").wait(400.0);
    assert!(desk.frozen("web"), "the new one is an app like any other");
}

#[test]
fn after_a_kill_the_next_helper_lets_go_of_everything_first() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").app("chat", 30, "3").wait(400.0);
    desk.act("park 0-1").unwrap();
    // One of them ends and another takes its name, and somebody else froze that.
    desk.unit(&path("chat"));
    desk.fake.borrow_mut().units.get_mut(&path("chat")).unwrap().frozen = true;
    let mut desk = desk.killed();
    assert!(desk.engine.recover().unwrap().is_empty());
    assert!(!desk.frozen("web") && desk.limits("web") == Limits::default());
    assert!(desk.frozen("chat"), "one that only has the name was touched");
    assert!(desk.recorded().is_empty());
}

#[test]
fn what_cannot_be_let_go_or_seen_stays_on_the_list() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").app("chat", 30, "3").app("gone", 40, "4").wait(400.0);
    desk.fake.borrow_mut().wont_thaw.insert(path("web"));
    desk.fake.borrow_mut().unknown.insert(path("chat"));
    desk.fake.borrow_mut().units.remove(&path("gone"));
    let mut desk = desk.killed();
    let stuck = desk.engine.recover().unwrap();
    assert_eq!(stuck, [path("chat"), path("web")]);
    assert_eq!(desk.recorded(), [path("chat"), path("web")]);
    desk.fake.borrow_mut().wont_thaw.clear();
    desk.fake.borrow_mut().unknown.clear();
    assert!(desk.engine.recover().unwrap().is_empty());
    assert!(desk.all_free());
}

#[test]
fn a_list_that_was_lost_costs_nobody_their_app() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0).act("park 0-1").unwrap();
    std::fs::write(desk.dir.path().join("held.json"), "{ broken").unwrap();
    let mut desk = desk.killed();
    assert!(desk.engine.recover().unwrap().is_empty());
    assert!(desk.all_free());
}

#[test]
fn what_would_not_be_frozen_is_tried_later_and_never_half() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2");
    desk.fake.borrow_mut().wont_freeze.insert(path("web"));
    desk.wait(400.0);
    assert!(!desk.frozen("web"));
    desk.fake.borrow_mut().wont_freeze.clear();
    desk.wait(10.0);
    assert!(desk.frozen("web"));
    // Limits that are refused don't keep it from being woken.
    desk.fake.borrow_mut().wont_limit.insert(path("web"));
    desk.show("2");
    assert!(!desk.frozen("web"));
    assert_eq!(desk.recorded(), [path("web")]);
    desk.fake.borrow_mut().wont_limit.clear();
    desk.wait(10.0);
    assert!(desk.limits("web") == Limits::default() && !desk.recorded().contains(&path("web")));
}

#[test]
fn a_messenger_dozes() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("org.telegram.desktop", 20, "2").wait(400.0);
    let (longest, ran) = desk.breaths("org.telegram.desktop", 300.0);
    assert!(longest <= 1.01 && ran > 0.1 && ran < 0.2, "{longest} {ran}");
    desk.act("set messages off").unwrap();
    let (longest, _) = desk.breaths("org.telegram.desktop", 60.0);
    assert!(longest > 3.0, "{longest}");
}

#[test]
fn a_busy_messenger_may_finish_but_not_forever() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("Slack", 20, "2").wait(400.0);
    let (mut ran, mut longest, mut began) = (0.0, 0.0_f64, None);
    let start = desk.now;
    while desk.now < start + 300.0 {
        let next = desk.settle();
        if desk.frozen("Slack") {
            began = None;
        } else {
            // It uses all it gets.
            desk.fake.borrow_mut().units.get_mut(&path("Slack")).unwrap().used += ((next - desk.now) * 1e6) as u64;
            ran += next - desk.now;
            longest = longest.max(next - *began.get_or_insert(desk.now));
        }
        desk.now = next;
    }
    assert!(longest > 1.0 && longest < 2.3 && ran / 300.0 < 0.36, "{longest} {}", ran / 300.0);
}

#[test]
fn on_screen_in_the_middle_of_a_breath() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("Slack", 20, "2").wait(400.0);
    while desk.frozen("Slack") {
        desk.now = desk.settle();
        desk.settle();
    }
    desk.show("2");
    assert_eq!(desk.level("Slack"), Level::Full);
    let (_, ran) = desk.breaths("Slack", 60.0);
    assert!(ran > 0.999 && !desk.recorded().contains(&path("Slack")));
}

#[test]
fn every_part_of_an_app_is_paused_with_it() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2");
    desk.unit(&path("web-tab"));
    desk.fake.borrow_mut().processes.insert(21, process(20, "renderer", &path("web-tab")));
    desk.hear(Event::Units).wait(400.0);
    assert!(desk.frozen("web") && desk.frozen("web-tab"));
    // Something of somebody else's turns up in there.
    desk.fake.borrow_mut().processes.insert(99, process(1, "server", &path("web-tab")));
    desk.hear(Event::Units).wait(70.0);
    desk.show("2").show("1").wait(400.0);
    assert!(!desk.frozen("web") && desk.why("web") == "shared");
    assert!(desk.act("now web").is_err());
}

#[test]
fn another_start_of_a_paused_app_wakes_it() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    assert!(desk.frozen("web"));
    desk.unit("app/app-Hyprland-web-2.scope");
    desk.hear(Event::Units);
    assert!(!desk.frozen("web"));
    desk.unit("app/app-Hyprland-other-2.scope");
    desk.wait(60.0).hear(Event::Units);
    assert!(desk.frozen("web"), "it has nothing to do with it");
}

#[test]
fn a_window_that_wants_to_be_seen_runs() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    desk.hear(Event::Urgent("20".into()));
    assert!(!desk.frozen("web"));
    desk.wait(70.0);
    assert!(desk.frozen("web"));
    desk.act("touch web").unwrap();
    assert!(!desk.frozen("web"));
    desk.act("touch nobody").unwrap();
    desk.wait(70.0);
    // A notification says which process sent it, here a helper with no window.
    desk.fake.borrow_mut().processes.insert(21, process(20, "helper", &path("web")));
    for nobody in ["touch pid:21000", "touch pid:", "touch pid:x", "touch pid:10"] {
        desk.act(nobody).unwrap();
        assert!(desk.frozen("web"), "{nobody}");
    }
    desk.act("touch pid:21").unwrap();
    assert!(!desk.frozen("web"));
}

#[test]
fn a_tray_icon_answers_whoever_it_belongs_to() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").app("chat", 30, "2").wait(400.0);
    desk.engine.act(&["tray", "chat", ""].map(str::to_owned), desk.now).unwrap();
    desk.wait(0.1);
    assert!(desk.frozen("web") && !desk.frozen("chat"));
    desk.wait(70.0);
    assert!(desk.frozen("chat"));
    desk.act("tray status_icon_1").unwrap();
    assert!(desk.all_free(), "it could be any of them");
    desk.wait(20.0);
    assert!(desk.frozen("web") && desk.frozen("chat"), "and soon they wait again");
}

#[test]
fn locked_what_is_on_screen_is_paused_too() {
    let mut desk = desk(json!({ "away": "always", "learn": false }));
    desk.app("files", 10, "1").app("web", 20, "2").app("steam", 30, "1").wait(100.0);
    desk.fake.borrow_mut().look.covered = true;
    desk.show("1").wait(50.0);
    assert!(!desk.frozen("files"));
    desk.wait(15.0);
    assert!(desk.frozen("files") && desk.frozen("web") && !desk.frozen("steam"));
    desk.fake.borrow_mut().look.covered = false;
    desk.show("1");
    assert!(!desk.frozen("files"), "it has to be there at once");
    desk.wait(1.0);
    assert!(!desk.frozen("web"), "plugged in and back, hidden apps are only slowed");
}

#[test]
fn idle_only_pauses_what_is_off_screen() {
    let mut desk = desk(json!({ "away": "always", "learn": false }));
    desk.app("files", 10, "1").app("web", 20, "2").wait(100.0).hear(Event::Idle(true)).wait(65.0);
    assert!(desk.frozen("web") && !desk.frozen("files"));
    desk.hear(Event::Idle(false)).wait(1.0);
    assert!(!desk.frozen("web"));
}

#[test]
fn what_keeps_it_awake_does_so_while_away() {
    let mut desk = desk(json!({ "away": "always", "learn": false }));
    desk.app("files", 10, "1");
    desk.fake.borrow_mut().busy.insert("files".into(), vec![Busy { why: "downloads".into(), full: false }]);
    desk.fake.borrow_mut().look.covered = true;
    desk.show("1").wait(900.0);
    assert_eq!((desk.level("files"), desk.why("files").as_str()), (Level::Slowed, "downloads"));
}

#[test]
fn seen_in_the_overview_every_app_is_live() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0).act("looking on").unwrap();
    assert!(!desk.frozen("web"));
    desk.wait(5.0).act("looking off").unwrap();
    assert!(desk.frozen("web"));
}

#[test]
fn by_hand_on_screen_until_it_is_looked_at_anew() {
    let mut desk = desk(pausing());
    desk.app("game", 10, "1").app("web", 20, "1").act("now active").unwrap();
    assert!(desk.frozen("game"));
    desk.wait(100.0);
    desk.fake.borrow_mut().look.active = "0x20".into();
    desk.hear(Event::Desktop).wait(10.0);
    assert_eq!(desk.level("game"), Level::Paused);
    desk.fake.borrow_mut().look.active = "0x10".into();
    desk.hear(Event::Desktop);
    assert!(!desk.frozen("game"));
}

#[test]
fn woken_by_hand_it_is_left_alone_for_a_while() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0).act("wake web").unwrap();
    desk.wait(290.0);
    assert!(!desk.frozen("web"));
    desk.wait(20.0);
    assert!(desk.frozen("web"));
    assert!(desk.act("wake nobody").is_err());
}

#[test]
fn copies_have_numbers_and_workspaces() {
    let mut desk = desk(pausing());
    desk.app("a", 10, "5").app("b", 20, "3").app("c", 30, "special:magic").app("files", 40, "1");
    for window in desk.fake.borrow_mut().look.windows.iter_mut().filter(|w| w.class != "files") {
        window.class = "kitty".into();
    }
    desk.show("1");
    let mut pick = |which: &str| {
        let keys = desk.engine.pick(which).unwrap_or_default();
        keys.iter().map(|key| key.rsplit('-').nth(1).unwrap().to_owned()).collect::<Vec<_>>().join(" ")
    };
    // In the order of their workspaces, special ones last.
    for (which, is) in [
        ("kitty", "b a c"),
        ("KITTY", "b a c"),
        ("kitty#1", "b"),
        ("kitty#3", "c"),
        ("kitty#4", ""),
        ("kitty@5", "a"),
        ("kitty@magic", "c"),
        ("@3", "b"),
        ("@special:magic", "c"),
        ("0x10", "a"),
        ("kit", "b a c"),
        ("active", "files"),
        ("nothing", ""),
        ("", ""),
        ("#1", ""),
    ] {
        assert_eq!(pick(which), is, "{which}");
    }
    assert!(desk.act("go kitty").is_err(), "it has to say which");
    desk.act("go kitty#2").unwrap();
    assert_eq!(desk.fake.borrow().went, ["0x10"]);
}

#[test]
fn going_to_an_app_prefers_the_window_nobody_sees() {
    let mut desk = desk(pausing());
    desk.app("web", 10, "1");
    let mut other = window("0x11", "web", 10, false);
    other.workspace = "4".into();
    desk.fake.borrow_mut().look.windows.push(other);
    desk.show("1").act("go web").unwrap();
    assert_eq!(desk.fake.borrow().went, ["0x11"]);
}

#[test]
fn an_apps_own_cores_and_limits() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2");
    desk.act("limit web --cores 0-1,4 --priority high --memory 2G").unwrap();
    let is = desk.limits("web");
    assert_eq!((write_list(&is.cores.unwrap()).as_str(), is.weight, is.memory), ("0-1,4", Some(300), Some(2 << 30)));
    // Hidden, only what is left of both.
    desk.wait(20.0);
    assert_eq!((desk.cores("web").as_str(), desk.limits("web").weight), ("4", Some(20)));
    desk.act("limit web --cores fast").unwrap();
    assert_eq!(desk.cores("web"), "0-3", "it was given no core at all");
    desk.act("limit web --cores any --priority normal --memory none").unwrap();
    desk.show("2");
    assert!(desk.all_free());
    assert!(desk.act("limit web --memory 100M").is_err(), "less than half of what it uses");
    assert!(
        desk.act("limit web --cores warp").is_err()
            && desk.act("limit web").is_err()
            && desk.act("limit web --cores").is_err()
    );
}

#[test]
fn only_for_now_ends_with_the_app() {
    let mut desk = desk(pausing());
    desk.app("web", 20, "1").act("limit web --cores slow --once").unwrap();
    assert_eq!(desk.cores("web"), "4-7");
    assert!(desk.engine.settings.rules().is_empty());
    desk.act("limit web --cores fast").unwrap();
    assert_eq!(desk.cores("web"), "0-3");
    let window = desk.fake.borrow_mut().look.windows.remove(0);
    desk.show("1");
    desk.fake.borrow_mut().look.windows.push(window);
    desk.show("1");
    assert_eq!(desk.cores("web"), "0-3");
}

#[test]
fn some_cores_always_stay_open() {
    let mut desk = desk(pausing());
    assert!(desk.act("park 0-7").is_err() && desk.act("park 0-6").is_err());
    desk.act("park 0-5").unwrap();
    // Written by hand, or on a computer that had more.
    for parked in ["0-7", "0-6", "0-99", "warp"] {
        desk.engine.settings.set("parked", parked).unwrap();
        desk.settle();
        let open = desk.fake.borrow().units["app"].limits.cores.clone().unwrap_or((0..8).collect());
        assert!(open.len() >= 2, "{parked} left {open:?}");
    }
    desk.act("park none").unwrap();
    desk.act("set cores quiet").unwrap();
    assert_eq!(desk.fake.borrow().units["app"].limits.cores, Some(BTreeSet::from([4, 5, 6, 7])));
    desk.act("set cores all").unwrap();
    assert!(desk.all_free());
}

#[test]
fn focus_gives_the_app_in_use_the_fast_cores() {
    let mut desk = desk(json!({ "cores": "focus" }));
    desk.app("game", 10, "1").app("web", 20, "1").app("steam", 30, "2");
    desk.unit(&path("sync"));
    desk.hear(Event::Units).wait(1.0);
    assert_eq!((desk.cores("game").as_str(), desk.cores("web").as_str()), ("any", "4-7"));
    assert_eq!((desk.cores("steam").as_str(), desk.cores("sync").as_str()), ("any", "4-7"));
    desk.fake.borrow_mut().look.active = "0x20".into();
    desk.hear(Event::Desktop);
    assert_eq!((desk.cores("game").as_str(), desk.cores("web").as_str()), ("4-7", "any"));
    desk.act("set cores all").unwrap();
    assert!(desk.all_free());
}

fn asked(desk: &mut Desk, from: u64, what: Value) -> Receiver<String> {
    let (answer, answers) = channel();
    desk.hear(Event::Asked { from, what, answer });
    answers
}

#[test]
fn a_hold_ends_with_whoever_has_it() {
    let mut desk = desk(json!({ "on": false, "apps": { "web": { "cores": "fast" } } }));
    desk.app("game", 10, "1").app("web", 20, "1").app("obs", 30, "2");
    let _hold = asked(&mut desk, 7, json!({ "hold": "Game Mode", "app": "game" }));
    let game = desk.limits("game");
    assert_eq!((game.cores, game.weight, game.kept_memory), (None, Some(500), Some(4 << 30)));
    assert_eq!((desk.cores("web").as_str(), desk.limits("web").weight), ("4-7", Some(20)));
    assert_eq!(desk.limits("obs"), Limits::default());
    // The user's own word for an app counts more, where it counts at all.
    desk.act("on").unwrap();
    assert_eq!(desk.cores("web"), "0-3");
    desk.act("off").unwrap();
    desk.hear(Event::Gone(7));
    assert!(desk.all_free());
}

#[test]
fn who_watches_is_told_of_changes_only() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2");
    let brief = asked(&mut desk, 1, json!({ "watch": "brief" }));
    let count = |heard: &Receiver<String>| {
        heard.try_iter().map(|text| serde_json::from_str(&text).unwrap()).collect::<Vec<Value>>()
    };
    assert_eq!(count(&brief).len(), 1);
    desk.wait(290.0);
    let said = count(&brief);
    assert_eq!(said.len(), 1, "slowed, and nothing more");
    assert_eq!((said[0]["slowed"].as_u64(), said[0]["apps"][0]["windows"][0].as_str()), (Some(1), Some("0x20")));
    desk.act("full files").unwrap();
    desk.wait(1.0);
    assert_eq!(count(&brief).last().unwrap()["always"], json!(["0x10"]), "the dock ticks it");
    desk.act("allow files").unwrap();
    desk.wait(1.0);
    assert_eq!(count(&brief).last().unwrap()["always"], json!([]));
    let full = asked(&mut desk, 2, json!({ "watch": "full" }));
    desk.wait(10.0);
    assert!(count(&full).len() >= 5);
    desk.hear(Event::Gone(2)).hear(Event::Gone(1));
    assert_eq!(desk.engine.tell_at, NEVER);
}

#[test]
fn the_panel_names_an_app_by_its_key() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(1.0);
    // Every unit of a user is under a name with an @ in it, which otherwise is for a workspace.
    let key = "user.slice/user@1000.service/app.slice/app-web-1.scope";
    desk.engine.apps[1].key = key.to_owned();
    assert_eq!(desk.engine.pick(key).unwrap(), [key]);
    assert_eq!(desk.engine.pick("web@2").unwrap(), [key]);
}

#[test]
fn always_full_speed_wakes_what_was_paused_by_hand() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(1.0);
    desk.act("now web").unwrap();
    desk.wait(1.0);
    assert!(desk.frozen("web"));
    desk.act("full 0x20").unwrap();
    desk.wait(1.0);
    assert!(!desk.frozen("web"));
    desk.act("allow web").unwrap();
    desk.wait(1.0);
    assert!(!desk.frozen("web"), "and it waits its time again");
}

#[test]
fn the_menu_turns_it_off_and_on() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(400.0);
    assert!(desk.frozen("web"));
    desk.act("toggle").unwrap();
    desk.wait(1.0);
    assert!(desk.all_free() && desk.engine.brief()["on"] == false);
    // Turned on again, a rest that was asked for before is over too.
    desk.act("pause 60").unwrap();
    desk.act("toggle").unwrap();
    let brief = desk.engine.brief();
    assert!(brief["on"] == true && brief["resting"] == false);
}

#[test]
fn an_app_can_be_given_a_rule_before_it_runs() {
    let mut desk = desk(pausing());
    let entry = |id: &str, name: &str, class: &str| Entry {
        id: id.into(),
        name: name.into(),
        class: class.into(),
        listed: true,
        ..Entry::default()
    };
    desk.engine.entries =
        Entries::of(vec![entry("org.web.Web", "The Web", "web"), entry("game", "Game", ""), entry("other", "O", "")]);
    desk.app("files", 10, "1");
    desk.act("limit org.web.Web --hidden leave --cores fast").unwrap();
    desk.act("full game").unwrap();
    assert!(desk.act("limit nothing.like.it --cores fast").is_err());
    // Its windows are called something else, and what was said counts all the same.
    desk.app("web", 20, "2").app("game", 30, "2").wait(400.0);
    assert!(!desk.frozen("web") && !desk.frozen("game"));
    assert_eq!(desk.cores("web"), "0-3");
    // What is said now that it runs goes with what was said before.
    desk.act("limit web --priority low").unwrap();
    let rules = desk.engine.settings.rules();
    assert_eq!(rules.keys().collect::<Vec<_>>(), ["org.web.Web"]);
    assert_eq!(rules["org.web.Web"], json!({ "hidden": "leave", "cores": "fast", "priority": "low" }));
    // Its own rule counts more than the list.
    desk.act("limit game --hidden pause").unwrap();
    desk.wait(400.0);
    assert!(desk.frozen("game") && !desk.frozen("web"));
    desk.act("reset web").unwrap();
    desk.act("reset game").unwrap();
    assert!(desk.engine.settings.ruled().is_empty());
    desk.wait(400.0);
    assert!(desk.frozen("web"));
}

#[test]
fn only_what_has_no_window_is_closed() {
    let mut desk = desk(pausing());
    desk.app("web", 10, "1");
    desk.unit(&path("sync"));
    desk.hear(Event::Units).wait(1.0);
    assert!(desk.act("close app-Hyprland-web-1.scope").is_err() && desk.act("close dbus.service").is_err());
    desk.act("close app-Hyprland-sync-1.scope").unwrap();
    assert_eq!(desk.fake.borrow().stopped, ["app-Hyprland-sync-1.scope"]);
}

#[test]
fn nothing_is_asked_again_and_again() {
    let mut desk = desk(json!({}));
    desk.app("files", 10, "1");
    assert_eq!(desk.settle(), NEVER, "with nothing hidden there is nothing to wait for");
    desk.app("web", 20, "2").wait(3600.0);
    let checks = desk.fake.borrow().checks;
    assert!(checks <= 62, "{checks} in an hour");
}

/// Uses this much of a core for so long, wherever it is allowed to.
fn work(desk: &mut Desk, name: &str, cores: f64, seconds: f64) {
    let end = desk.now + seconds;
    while desk.now < end {
        let next = desk.settle().min(end).min(desk.now + 5.0);
        if !desk.frozen(name) {
            desk.fake.borrow_mut().units.get_mut(&path(name)).unwrap().used += ((next - desk.now) * cores * 1e6) as u64;
        }
        desk.now = next;
    }
}

#[test]
fn one_that_is_often_come_back_to_is_left_longer() {
    let mut desk = desk(json!({ "plugged": "slow-pause" }));
    desk.app("files", 10, "1").app("web", 20, "2");
    for _ in 0..4 {
        desk.show("2").wait(30.0).show("1").wait(280.0);
    }
    desk.show("2").wait(5.0).show("1").wait(301.0);
    assert!(!desk.frozen("web"), "it is come back to about now");
    let web = desk.act("status").unwrap()["apps"][1].clone();
    assert_eq!((web["waitWhy"][0].as_str(), web["wait"].as_f64()), (Some("often"), Some(322.0)));
    desk.wait(30.0);
    assert!(desk.frozen("web"));
    // Woken right after that, it was in vain.
    desk.show("2");
    assert_eq!(desk.engine.habits.of("web").restless, 1.0 - 0.0);
    assert!(desk.act("status").unwrap()["habits"][0]["changed"].is_u64());
    desk.act("forget web").unwrap();
    assert_eq!(desk.engine.habits.of("web"), Habit::default());
}

#[test]
fn coming_back_to_the_computer_says_nothing_of_the_apps() {
    let mut desk = desk(json!({ "away": "always" }));
    desk.app("files", 10, "1").app("web", 20, "1");
    for _ in 0..5 {
        desk.fake.borrow_mut().look.covered = true;
        desk.show("1").wait(200.0);
        desk.fake.borrow_mut().look.covered = false;
        desk.show("1").wait(20.0);
    }
    assert!(desk.engine.habits.of("web").gaps.is_empty() && desk.engine.habits.of("web").restless == 0.0);
}

#[test]
fn on_battery_it_is_paused_after_what_is_set() {
    let mut desk = desk(json!({ "pauseAfter": 10 }));
    desk.fake.borrow_mut().percent = Some(80);
    desk.app("files", 10, "1").app("web", 20, "2").hear(Event::Power { battery: true, saver: false }).wait(595.0);
    assert!(!desk.frozen("web"));
    desk.wait(100.0);
    assert!(desk.frozen("web"));
    // With little left, sooner.
    desk.show("2");
    desk.fake.borrow_mut().percent = Some(15);
    desk.hear(Event::Power { battery: true, saver: false }).show("1").wait(215.0);
    assert!(desk.frozen("web"));
}

#[test]
fn what_is_not_used_is_counted() {
    let mut desk = desk(json!({ "plugged": "slow-pause", "learn": false }));
    desk.app("files", 10, "1").app("web", 20, "2").hear(Event::Power { battery: true, saver: false });
    work(&mut desk, "web", 0.5, 300.0 + 3600.0);
    let saved = desk.engine.saved.all;
    // Half a core for an hour, less what it had in its breaths.
    assert!(saved.processor > 1500.0 && saved.processor < 1800.0, "{saved:?}");
    assert!((saved.paused - 60.0).abs() < 2.0 && saved.battery > 4.0 && saved.battery < 5.1, "{saved:?}");
    assert_eq!(desk.engine.saved.pauses, 1);
    // From being slowed down on, not only from being paused.
    let apps: Vec<_> = desk.engine.saved.hours.iter().map(|hour| hour.apps["web"]).collect();
    assert!((apps.iter().sum::<f64>() - 65.0).abs() < 2.0, "{apps:?}");
    assert!(desk.act("status").unwrap()["saved"]["hours"][0]["processor"].as_f64() > Some(1000.0));
    desk.act("forget").unwrap();
    assert_eq!(desk.engine.saved.all.processor, 0.0);
}

#[test]
fn memory_is_handed_back_in_pieces_and_never_below_half() {
    let mut desk = desk(json!({ "plugged": "slow-pause", "learn": false, "memory": "always" }));
    desk.app("files", 10, "1").app("web", 20, "2").app("small", 30, "2");
    desk.fake.borrow_mut().units.get_mut(&path("small")).unwrap().memory = 100 << 20;
    let has = |desk: &Desk, name: &str| desk.fake.borrow().units[&path(name)].memory >> 20;
    desk.wait(300.0 + 1700.0);
    assert_eq!(has(&desk, "web"), 1024, "not in the first half hour");
    desk.wait(200.0);
    assert_eq!(has(&desk, "web"), 921);
    desk.wait(600.0);
    assert!(has(&desk, "web") < 900 && has(&desk, "web") > 800);
    desk.wait(36000.0);
    assert_eq!((has(&desk, "web"), has(&desk, "small")), (512, 100));
    assert_eq!(desk.act("status").unwrap()["saved"]["memory"], 512 << 20);
}

#[test]
fn memory_is_only_taken_when_it_is_short() {
    let mut desk = desk(pausing());
    desk.app("files", 10, "1").app("web", 20, "2").wait(9000.0);
    assert_eq!(desk.fake.borrow().units[&path("web")].memory, 1 << 30);
    desk.fake.borrow_mut().short = true;
    desk.wait(700.0);
    assert!(desk.fake.borrow().units[&path("web")].memory < 1 << 30);
    desk.act("set memory never").unwrap();
    let now = desk.fake.borrow().units[&path("web")].memory;
    desk.wait(9000.0);
    assert_eq!(desk.fake.borrow().units[&path("web")].memory, now);
}

#[test]
fn one_that_is_busy_unseen_is_told_about_once_a_day() {
    let mut desk = desk(json!({}));
    desk.app("files", 10, "1").app("web", 20, "2");
    work(&mut desk, "web", 0.9, 500.0);
    assert!(desk.fake.borrow().told.is_empty());
    work(&mut desk, "web", 0.9, 7200.0);
    assert_eq!(desk.fake.borrow().told, ["web is busy"]);
    desk.fake.borrow_mut().clock += 86400;
    work(&mut desk, "web", 0.2, 3000.0);
    assert_eq!(desk.fake.borrow().told.len(), 1);
    // At work on something it should be at work on.
    desk.fake.borrow_mut().busy.insert("web".into(), vec![Busy { why: "downloads".into(), full: false }]);
    work(&mut desk, "web", 0.9, 3000.0);
    assert_eq!(desk.fake.borrow().told.len(), 1);
    desk.fake.borrow_mut().busy.clear();
    work(&mut desk, "web", 0.9, 3000.0);
    assert_eq!(desk.fake.borrow().told.len(), 2);
}

#[test]
fn one_that_stands_still_for_its_limit_is_told_about() {
    let mut desk = desk(json!({}));
    desk.app("web", 20, "1").act("limit web --memory 600M").unwrap();
    desk.wait(300.0);
    assert!(desk.fake.borrow().told.is_empty());
    desk.fake.borrow_mut().starved.insert(path("web"));
    desk.wait(600.0);
    assert_eq!(desk.fake.borrow().told, ["web is held back"]);
}

/// Small, and the same every time for the same seed.
struct Dice(u64);

impl Dice {
    fn roll(&mut self, sides: usize) -> usize {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 11) as usize % sides
    }

    fn one<'a, T>(&mut self, of: &'a [T]) -> &'a T {
        &of[self.roll(of.len())]
    }

    fn json(&mut self, depth: usize) -> Value {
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

fn seeds(of: u64) -> impl Iterator<Item = Dice> {
    let times = std::env::var("BACKSTAGE_SEEDS").ok().and_then(|text| text.parse().ok()).unwrap_or(1);
    (1..=of * times).map(|seed| Dice(seed.wrapping_mul(0x9e37_79b9_7f4a_7c15) | 1))
}

#[test]
fn any_settings_file_is_tamed() {
    for mut dice in seeds(4000) {
        let mine = settings(dice.json(0));
        assert!(
            (1.0..=60.0).contains(&mine.number("pauseAfter")) && (30.0..=3600.0).contains(&mine.number("idleAfter"))
        );
        assert!(["all", "quiet", "focus"].contains(&mine.text("cores").as_str()));
        for class in ["steam", "x", ""] {
            let rule = mine.rule(class);
            assert!(rule.processor.is_none_or(|percent| (1..=100).contains(&percent)) && rule.memory != Some(0));
            let _ = mine.lists("full", class);
        }
    }
}

#[test]
fn whatever_hyprland_answers() {
    for mut dice in seeds(3000) {
        let window = |dice: &mut Dice| {
            json!({ "address": dice.one(&["0x1", "0x2", ""]), "class": dice.json(4), "pid": dice.one(&[10, 20, 0, 1, -5]),
                "workspace": dice.json(2), "mapped": dice.json(4), "hidden": dice.json(4), "pinned": dice.json(4) })
        };
        let clients: Value =
            (0..dice.roll(6)).map(|_| if dice.roll(4) == 0 { dice.json(0) } else { window(&mut dice) }).collect();
        let monitors: Value = (0..dice.roll(4)).map(|_| dice.json(0)).collect();
        let Some(look) = Look::read(&monitors, &clients, &dice.json(0), dice.roll(2) == 0) else { continue };
        let mut desk = desk(pausing());
        desk.app("web", 10, "1").app("chat", 20, "2");
        desk.fake.borrow_mut().look = look;
        desk.hear(Event::Desktop).wait(400.0);
        desk.act("status").unwrap();
        assert!(desk.engine.let_go(desk.now) && desk.all_free());
    }
}

const APPS: [&str; 6] = ["files", "web", "Slack", "kitty", "steam", "player"];

/// Everything a session does, in any order, with every rule checked after every step.
#[test]
fn random_sessions_break_no_rule() {
    let all: Vec<(usize, Dice)> = seeds(240).enumerate().collect();
    std::thread::scope(|scope| {
        for part in all.chunks(all.len().div_ceil(12)) {
            scope.spawn(move || part.iter().for_each(|(seed, dice)| random_session(*seed, Dice(dice.0))));
        }
    });
}

fn random_session(seed: usize, mut dice: Dice) {
    {
        let mut desk = desk(json!({ "plugged": "slow-pause", "pauseAfter": 1, "away": "always" }));
        for (at, name) in APPS.iter().enumerate() {
            desk.app(name, 10 + at as u32 * 10, &(at % 3 + 1).to_string());
        }
        for step in 0..250 {
            let name = *dice.one(&APPS);
            let what = dice.roll(34);
            match what {
                0..=5 => drop(desk.show(&(dice.roll(4) + 1).to_string())),
                6 => {
                    let covered = dice.roll(2) == 0;
                    desk.fake.borrow_mut().look.covered = covered;
                    desk.hear(Event::Desktop);
                }
                7 => drop(desk.hear(Event::Idle(dice.roll(2) == 0))),
                8 => drop(desk.sound((dice.roll(2) == 0).then_some(name))),
                9 => drop(desk.hear(Event::Copied)),
                10 => drop(desk.hear(Event::Power { battery: dice.roll(2) == 0, saver: dice.roll(4) == 0 })),
                11 => drop(desk.act(&format!("now {name}"))),
                12 => drop(desk.act(&format!("wake {name}"))),
                13 => drop(desk.act(dice.one(&["wake", "off", "on", "pause", "pause 1", "resume", "on"]))),
                14 => {
                    drop(desk.act(&format!("limit {name} --cores {}", dice.one(&["fast", "slow", "any", "0", "2-5"]))))
                }
                15 => {
                    drop(desk.act(&format!(
                        "limit {name} --hidden {} --once",
                        dice.one(&["leave", "slow", "pause", "none"])
                    )))
                }
                16 => drop(desk.act(&format!("park {}", dice.one(&["fast", "slow", "none", "0-1", "3,6"])))),
                17 => drop(desk.act(&format!("set cores {}", dice.one(&["all", "quiet", "focus"])))),
                18 => drop(desk.act(&format!("looking {}", dice.one(&["on", "off", "off"])))),
                19 => {
                    // It ends, and comes back under the same name.
                    let there = desk.fake.borrow().units.contains_key(&path(name));
                    if there && dice.roll(2) == 0 {
                        desk.fake.borrow_mut().units.remove(&path(name));
                    } else {
                        desk.unit(&path(name));
                    }
                    desk.hear(Event::Units);
                }
                20 => {
                    let mut fake = desk.fake.borrow_mut();
                    let at = dice.roll(fake.look.windows.len().max(1));
                    if let Some(window) = fake.look.windows.get_mut(at) {
                        window.workspace = (dice.roll(4) + 1).to_string();
                    }
                }
                21 => {
                    let blind = dice.roll(3) == 0;
                    desk.fake.borrow_mut().blind = blind;
                    desk.hear(Event::Desktop);
                }
                22 => {
                    let mut fake = desk.fake.borrow_mut();
                    fake.wont_thaw.clear();
                    if dice.roll(3) == 0 {
                        fake.wont_thaw.insert(path(name));
                    }
                }
                23 => {
                    let mut fake = desk.fake.borrow_mut();
                    (fake.wont_freeze, fake.wont_limit) = (HashSet::new(), HashSet::new());
                    if dice.roll(3) == 0 {
                        fake.wont_freeze.insert(path(name));
                        fake.wont_limit.insert(path(dice.one(&APPS)));
                    }
                }
                24 => {
                    let doubted = dice.roll(4) == 0;
                    desk.fake.borrow_mut().look.doubted = doubted;
                    desk.hear(Event::Desktop);
                }
                25 => {
                    let mut fake = desk.fake.borrow_mut();
                    let busy = if dice.roll(2) == 0 {
                        vec![]
                    } else {
                        vec![Busy { why: "command".into(), full: dice.roll(2) == 0 }]
                    };
                    fake.busy.insert(name.into(), busy);
                }
                26 => {
                    let (done, _) = channel();
                    desk.hear(Event::Leaving(Some(done)));
                    assert!(
                        !desk.fake.borrow().wont_thaw.is_empty()
                            || desk.fake.borrow().units.values().all(|unit| !unit.frozen)
                    );
                    desk.hear(Event::Leaving(None));
                }
                27 => {
                    // Killed on the spot, and started again.
                    desk = desk.killed();
                    let stuck = desk.engine.recover().unwrap();
                    let fake = desk.fake.borrow();
                    let left: Vec<_> = fake
                        .units
                        .iter()
                        .filter(|(_, u)| u.frozen || u.limits != Limits::default())
                        .map(|(p, _)| p)
                        .collect();
                    assert!(
                        left.iter().all(|path| stuck.contains(path)),
                        "seed {seed} step {step}: {left:?} but {stuck:?}"
                    );
                }
                _ => {}
            }
            for unit in desk.fake.borrow_mut().units.values_mut().filter(|unit| !unit.frozen) {
                unit.used += *dice.one(&[0, 0, 1000, 400_000]);
            }
            desk.wait(*dice.one(&[0.05, 0.2, 1.0, 5.0, 30.0, 120.0]));
            check(&desk, &format!("seed {seed} step {step} after {what}"));
        }
        let mut fake = desk.fake.borrow_mut();
        (fake.wont_thaw, fake.wont_limit) = (HashSet::new(), HashSet::new());
        drop(fake);
        assert!(desk.engine.let_go(desk.now), "seed {seed}: {:?} {:?}", desk.engine.holding, desk.fake.borrow().units);
        assert!(desk.all_free() && desk.recorded().is_empty(), "seed {seed}");
    }
}

fn check(desk: &Desk, at: &str) {
    let recorded = desk.recorded();
    let fake = desk.fake.borrow();
    let engine = &desk.engine;
    let time = desk.now;
    for (path, unit) in &fake.units {
        if unit.frozen || unit.limits != Limits::default() {
            assert!(recorded.contains(path), "{at}: {path} is held and not on the list");
        }
        if let Some(cores) = &unit.limits.cores {
            assert!(!cores.is_empty(), "{at}: {path} has no core");
        }
        // One that would not wake is tried again a second later.
        let waits = engine.holding.get(path).is_some_and(|holding| holding.failed.is_some());
        if !unit.frozen || waits {
            continue;
        }
        assert!(!fake.blind || !engine.blind, "{at}: {path} is frozen and nobody knows what is on screen");
        assert!(engine.on() && time >= engine.resting_until, "{at}: {path} is frozen while Backstage is off");
        let app = engine
            .apps
            .iter()
            .find(|app| app.units.contains(path))
            .unwrap_or_else(|| panic!("{at}: {path} is nobody's"));
        let track = &engine.tracks[&app.key];
        assert_eq!(track.level, Level::Paused, "{at}: {path}");
        let by_hand = track.by_hand != ByHand::No;
        assert!(by_hand || !engine.looking, "{at}: {path} is frozen in the overview");
        assert!(
            by_hand || !engine.listed("full", app) || engine.rule(app).hidden.is_some(),
            "{at}: {path} is always to run"
        );
        let shown = app.windows.iter().any(|window| window.shown);
        assert!(!shown || by_hand || engine.covered.is_some(), "{at}: {path} is frozen on screen");
        assert!(by_hand || !engine.media.contains_key(path), "{at}: {path} is frozen while it plays");
    }
}
