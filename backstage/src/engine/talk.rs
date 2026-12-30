//! What the engine says of itself, and does when it is asked to.

use super::*;

fn words(what: &Value) -> Vec<String> {
    what.as_array().into_iter().flatten().filter_map(Value::as_str).map(str::to_owned).collect()
}

fn number_of(workspace: &str) -> i64 {
    workspace.parse().unwrap_or(i64::MAX)
}

impl<G: Ground> Engine<G> {
    pub(super) fn asked(&mut self, from: u64, what: &Value, answer: Sender<String>, now: f64) {
        if what["watch"].is_string() {
            let full = what["watch"] == "full";
            self.watchers.insert(from, Watcher { answer, full, looks: 0, said: String::new() });
            self.tell_at = now;
            return;
        }
        if let Some(name) = what["hold"].as_str() {
            let app = what["app"].as_str().unwrap_or_default().to_owned();
            self.holds.insert(from, Hold { name: name.to_owned(), app });
            let _ = answer.send(json!({ "ok": true }).to_string());
            return;
        }
        let said = match self.act(&words(&what["do"]), now) {
            Ok(said) => said,
            Err(problem) => json!({ "error": format!("{problem:#}") }),
        };
        let _ = answer.send(said.to_string());
    }

    pub fn act(&mut self, words: &[String], now: f64) -> Result<Value> {
        let words: Vec<&str> = words.iter().map(String::as_str).collect();
        let time = now * self.hurry;
        match words.as_slice() {
            ["status"] => {
                self.look_again = true;
                self.settle(now);
                return Ok(self.everything(now));
            }
            ["wake"] | ["wake", "all"] => {
                self.touch(|_, _| true, KEEP_WOKEN, now);
            }
            ["wake", which] => {
                let keys = self.pick(which)?;
                self.touch(|app, _| keys.contains(&app.key), KEEP_WOKEN, now);
            }
            // Someone clicked its notification or its icon in the tray, or opened a file with it.
            ["touch", which] if which.starts_with("pid:") => {
                let sender = which[4..].parse().ok().and_then(|pid| self.ground.processes().0.remove(&pid));
                if let Some(sender) = sender {
                    self.touch(|app, _| app.units.contains(&sender.unit), KEEP_TOUCHED, now);
                }
            }
            ["touch", which] => {
                if let Ok(keys) = self.pick(which) {
                    self.touch(|app, _| keys.contains(&app.key), KEEP_TOUCHED, now);
                }
            }
            // A tray icon rarely says whose it is. Then it could be any paused app's.
            ["tray", names @ ..] => {
                let mut keys = BTreeSet::new();
                for name in names.iter().filter(|name| !name.is_empty()) {
                    keys.extend(self.pick(name).unwrap_or_default());
                }
                let keep = if keys.is_empty() { KEEP_TOUCHED / 4.0 } else { KEEP_TOUCHED };
                self.touch(|app, _| keys.is_empty() || keys.contains(&app.key), keep, now);
            }
            ["media"] => {
                let played = self.played.clone();
                self.touch(|app, _| played.contains(&app.key), KEEP_TOUCHED, now);
            }
            ["now", which] => {
                if !self.on() {
                    bail!("Backstage is off");
                }
                for key in self.pick(which)? {
                    let Some(app) = self.apps.iter().find(|app| app.key == key) else { continue };
                    if !app.can_be_held() {
                        bail!("{} is not in a unit of its own, so it can't be paused by itself", app.class);
                    }
                    if app.shared {
                        bail!("something else runs in {} too, and would be paused with it", app.class);
                    }
                    let by_hand = if app.shown() { ByHand::Seen { left: !self.in_use(app) } } else { ByHand::Hidden };
                    let track = self.tracks.entry(key).or_default();
                    (track.by_hand, track.kept_until) = (by_hand, 0.0);
                }
            }
            ["go", which] => {
                let keys = self.pick(which)?;
                let [key] = keys.as_slice() else { bail!("{which} is {} apps; say which one", keys.len()) };
                self.touch(|app, _| app.key == *key, KEEP_TOUCHED, now);
                self.settle(now);
                let app = self.apps.iter().find(|app| app.key == *key).context("it is gone")?;
                // One that isn't on screen is what somebody who asks is after.
                let window = app
                    .windows
                    .iter()
                    .find(|window| !window.shown)
                    .or(app.windows.first())
                    .context("it has no window")?;
                let address = window.address.clone();
                self.ground.go_to(&address)?;
            }
            ["full", which] | ["allow", which] => {
                let full = words[0] == "full";
                for class in self.classes(which)? {
                    self.settings.list("full", &class, full)?;
                    // Full speed is not paused, whoever paused it.
                    for app in self.apps.iter().filter(|app| full && self.settings.name_of(app) == class) {
                        if let Some(track) = self.tracks.get_mut(&app.key) {
                            track.by_hand = ByHand::No;
                        }
                    }
                    self.settings.give(&class, &[("hidden".into(), "none".into())])?;
                }
            }
            ["pause"] => self.resting_until = f64::INFINITY,
            ["pause", minutes] => {
                let minutes: f64 =
                    minutes.parse().ok().filter(|m| (1.0..=1440.0).contains(m)).context("say how many minutes")?;
                self.resting_until = time + minutes * 60.0;
            }
            ["resume"] => self.resting_until = 0.0,
            ["on" | "off"] => {
                self.settings.set("on", if words[0] == "on" { "true" } else { "false" })?;
                self.resting_until = 0.0;
            }
            ["toggle"] => {
                self.settings.set("on", if self.on() { "false" } else { "true" })?;
                self.resting_until = 0.0;
            }
            ["limit", which, rest @ ..] => self.limit(which, rest)?,
            // As if nothing had ever been said about it.
            ["reset", which] => {
                for class in self.classes(which)? {
                    self.settings.reset(&class)?;
                }
            }
            ["park", what] => {
                let threads = if matches!(*what, "none" | "all") {
                    BTreeSet::new()
                } else {
                    self.cores.named(what).context("say fast, slow, none, or cores such as 0-7")?
                };
                let open =
                    self.cores.all.iter().filter(|core| core.threads.iter().any(|t| !threads.contains(t))).count();
                if open < LEAST_CORES.min(self.cores.all.len()) {
                    bail!("at least {LEAST_CORES} cores stay open");
                }
                self.settings.set("parked", &write_list(&threads))?;
                self.settings.set("cores", "all")?;
            }
            ["set", name, value] => self.settings.set(name, value)?,
            ["forget"] | ["forget", "all"] => {
                let clock = self.ground.clock();
                self.habits.forget(None);
                self.saved.forget(clock);
                self.write_down();
            }
            ["forget", which] => {
                if self.habits.all().any(|(class, _)| class == which) {
                    self.habits.forget(Some(which));
                } else {
                    for class in self.classes(which)? {
                        self.habits.forget(Some(&class));
                    }
                }
                self.write_down();
            }
            ["looking", on] => self.looking = *on == "on",
            ["look"] => self.look_again = true,
            ["close", unit] => {
                let path = self.background.iter().find(|path| path.rsplit('/').next() == Some(unit)).cloned();
                let path = path.filter(|path| !self.apps.iter().any(|app| app.units.contains(path)));
                self.ground.stop(
                    path.context("only what runs without a window is closed from here")?
                        .rsplit('/')
                        .next()
                        .unwrap_or_default(),
                )?;
            }
            _ => bail!("{} is not something Backstage does", words.join(" ")),
        }
        Ok(json!({ "ok": true }))
    }

    fn limit(&mut self, which: &str, rest: &[&str]) -> Result<()> {
        let (mut changes, mut once) = (Vec::new(), false);
        let mut rest = rest.iter();
        while let Some(word) = rest.next() {
            match word.strip_prefix("--") {
                Some("once") => once = true,
                Some(what) => changes.push((
                    what.to_owned(),
                    (*rest.next().with_context(|| format!("{word} needs a value"))?).to_owned(),
                )),
                None => bail!("{word} is not a limit"),
            }
        }
        if changes.is_empty() {
            bail!("say what: --hidden, --cores, --priority, --processor or --memory");
        }
        let keys = self.pick(which);
        if let Some(memory) =
            changes.iter().find(|(what, _)| what == "memory").and_then(|(_, value)| settings::bytes(value))
        {
            for key in keys.iter().flatten() {
                let units =
                    self.apps.iter().find(|app| app.key == *key).map(|app| app.units.clone()).unwrap_or_default();
                let uses: u64 = units.iter().map(|unit| self.ground.memory(unit)).sum();
                if memory < uses / 2 {
                    bail!("it uses {} MB; less than half of that would bring it to a halt", uses >> 20);
                }
            }
        }
        if once {
            for key in keys? {
                let mut rule = self.once.get(&key).cloned().unwrap_or_default();
                settings::change(&mut rule, &changes)?;
                self.once.insert(key, rule);
            }
            return Ok(());
        }
        for class in self.classes(which)? {
            self.settings.give(&class, &changes)?;
            // What was only for now gives way to what was just said.
            for app in self.apps.iter().filter(|app| self.settings.name_of(app) == class) {
                if let Some(rule) = self.once.get_mut(&app.key) {
                    changes.iter().for_each(|(what, _)| drop(rule.remove(what)));
                }
            }
        }
        Ok(())
    }

    /// The kinds of app a name stands for. One that isn't running is taken at its word if
    /// it has a rule already or is installed.
    fn classes(&mut self, which: &str) -> Result<BTreeSet<String>> {
        if self.settings.has_rule(which) || self.settings.lists("full", which) {
            return Ok(BTreeSet::from([which.to_owned()]));
        }
        // Settings has any app that is installed to choose from, by its desktop entry.
        let installed = self.entries.find(which).is_some_and(|entry| entry.id == which);
        let keys = if installed { Vec::new() } else { self.pick(which)? };
        let meant = self.apps.iter().filter(|app| if installed { app.id == which } else { keys.contains(&app.key) });
        let names: BTreeSet<String> = meant.map(|app| self.settings.name_of(app).to_owned()).collect();
        Ok(if names.is_empty() { BTreeSet::from([which.to_owned()]) } else { names })
    }

    /// `kitty`, `kitty#2`, `kitty@3` for the one on workspace 3, `@3` for all of them there,
    /// `active`, or a window's address.
    pub fn pick(&mut self, which: &str) -> Result<Vec<String>> {
        // The panel says exactly which. A key is a path, with an @ of its own.
        if let Some(app) = self.apps.iter().find(|app| app.key == which) {
            return Ok(vec![app.key.clone()]);
        }
        let none = || format!("nothing is running that is called {which}");
        let (name, copy) = match which.rsplit_once('#') {
            Some((name, copy)) if copy.parse::<usize>().is_ok() => (name, copy.parse::<usize>().ok()),
            _ => (which, None),
        };
        let (name, workspace) = match name.rsplit_once('@') {
            Some((name, workspace)) => (name, Some(workspace.to_owned())),
            None => (name, None),
        };
        if name.is_empty() && workspace.as_ref().is_none_or(String::is_empty) {
            bail!("say which app");
        }
        let on = |app: &App| {
            let is = |at: &str, want: &str| at == want || at.strip_prefix("special:") == Some(want);
            workspace.as_ref().is_none_or(|want| app.windows.iter().any(|window| is(&window.workspace, want)))
        };
        let address = name.trim_start_matches("0x").to_owned();
        let want = name.to_lowercase();
        let mut ranked: Vec<(u8, String)> = Vec::new();
        for app in &self.apps {
            let entry = self.entries.find(&app.class).unwrap_or_default();
            let same = |text: &str| text.to_lowercase() == want;
            let window =
                name.starts_with("0x") && app.windows.iter().any(|w| w.address.trim_start_matches("0x") == address);
            let all_there = want.is_empty() && workspace.is_some();
            let rank = if all_there || window || app.key == name || want == "active" && self.in_use(app) {
                0
            } else if same(&app.class) || same(&entry.name) || same(&entry.id) {
                1
            } else if want.is_empty() || want == "active" {
                continue;
            } else if app.class.to_lowercase().contains(&want) || entry.name.to_lowercase().contains(&want) {
                2
            } else {
                continue;
            };
            if on(app) && copy.is_none_or(|copy| copy == app.copy) {
                ranked.push((rank, app.key.clone()));
            }
        }
        let best = ranked.iter().map(|(rank, _)| *rank).min().with_context(none)?;
        Ok(ranked.into_iter().filter(|(rank, _)| *rank == best).map(|(_, key)| key).collect())
    }

    pub(super) fn publish(&mut self, now: f64) -> f64 {
        if self.watchers.is_empty() {
            self.tell_at = NEVER;
            return NEVER;
        }
        let brief = self.brief();
        let text = brief.to_string();
        let due = now >= self.tell_at;
        let news = |watcher: &Watcher| watcher.said != text || watcher.full && due;
        if !self.watchers.values().any(news) {
            return self.tell_at;
        }
        let full = if self.watchers.values().any(|w| w.full && news(w)) {
            self.everything(now).to_string()
        } else {
            String::new()
        };
        self.watchers.retain(|_, watcher| {
            if watcher.said == text && !(watcher.full && due) {
                return true;
            }
            watcher.said.clone_from(&text);
            watcher.looks += 1;
            watcher.answer.send(if watcher.full { full.clone() } else { text.clone() }).is_ok()
        });
        // The first look has nothing to compare what it reads with, so the next is soon.
        let soon = self.watchers.values().any(|watcher| watcher.full && watcher.looks < 2);
        let full = self.watchers.values().any(|watcher| watcher.full);
        self.tell_at = if soon {
            now + 0.5
        } else if full {
            now + 2.0
        } else {
            NEVER
        };
        self.tell_at
    }

    /// For the bar and the dock: only what isn't as usual.
    pub fn brief(&mut self) -> Value {
        let mut apps = Vec::new();
        let mut always = Vec::new();
        let (mut paused, mut slowed) = (0, 0);
        for app in &self.apps {
            if self.always_full(app) {
                always.extend(app.windows.iter().map(|window| &window.address));
            }
            let level = self.tracks.get(&app.key).map_or(Level::Full, |track| track.level);
            match level {
                Level::Full => continue,
                Level::Slowed => slowed += 1,
                Level::Paused => paused += 1,
            }
            let name = self.entries.find(&app.class).map_or(app.class.clone(), |entry| entry.name);
            let windows: Vec<&String> = app.windows.iter().map(|window| &window.address).collect();
            apps.push(json!({ "key": app.key, "class": app.class, "name": name, "level": level_name(level), "windows": windows }));
        }
        let resting = self.resting_until.is_infinite() || self.resting_until > 0.0;
        json!({
            "on": self.on(), "resting": resting, "paused": paused, "slowed": slowed, "parked": self.parked_cores(),
            "mode": self.settings.text("cores"), "hold": self.hold().map(|hold| hold.name.clone()), "apps": apps,
            "always": always,
        })
    }

    fn parked_cores(&self) -> usize {
        let parked = self.parked();
        self.cores.all.iter().filter(|core| core.threads.iter().all(|t| parked.contains(t))).count()
    }

    fn uses(&mut self, key: &str, units: &BTreeSet<String>, now: f64) -> (f64, u64) {
        let used: u64 = units.iter().map(|unit| self.ground.used(unit)).sum();
        let memory = units.iter().map(|unit| self.ground.memory(unit)).sum();
        let (then, before, mut percent) = self.usage.get(key).copied().unwrap_or((now, used, 0.0));
        if now - then >= 0.4 {
            percent = used.saturating_sub(before) as f64 / (now - then) / 1e4;
        } else if self.usage.contains_key(key) {
            return (percent, memory);
        }
        self.usage.insert(key.to_owned(), (now, used, percent));
        (percent, memory)
    }

    pub fn everything(&mut self, now: f64) -> Value {
        let mut out = self.brief();
        let time = now * self.hurry;
        let mut apps = Vec::new();
        for app in self.apps.clone() {
            let (processor, memory) = self.uses(&app.key, &app.units, now);
            let entry = self.entries.find(&app.class).unwrap_or_default();
            let track = self.tracks.get(&app.key).cloned().unwrap_or_default();
            let problem =
                app.units.iter().find_map(|unit| self.holding.get(unit)?.failed.as_ref().map(|(why, _)| why.clone()));
            let (wait, wait_why) = self.wait_for(&app);
            let mut windows = app.windows.clone();
            windows.sort_by_key(|window| number_of(&window.workspace));
            let windows: Vec<Value> = windows
                .iter()
                .map(|w| json!({ "address": w.address, "title": w.title, "workspace": w.workspace, "shown": w.shown }))
                .collect();
            apps.push(json!({
                "key": app.key, "class": app.class, "name": if entry.name.is_empty() { app.class.clone() } else { entry.name },
                "icon": entry.icon, "id": entry.id, "copy": app.copy, "copies": app.copies, "windows": windows,
                "shown": app.shown(), "active": self.in_use(&app), "own": app.can_be_held(),
                "level": level_name(track.level), "why": track.why, "byHand": track.by_hand != ByHand::No,
                "due": track.due.map(|due| ((due - time).max(0.0)) as u64),
                "hiddenFor": track.hidden_since.map(|since| (time - since).max(0.0) as u64),
                "processor": (processor * 10.0).round() / 10.0, "memory": memory, "wait": wait.round(), "waitWhy": wait_why,
                "full": self.always_full(&app), "rule": self.settings.rules().get(self.settings.name_of(&app)), "once": self.once.get(&app.key), "problem": problem,
            }));
        }
        out["apps"] = json!(apps);
        let known: HashSet<String> = self.apps.iter().flat_map(|app| app.units.iter().cloned()).collect();
        let mut background = Vec::new();
        for path in self.background.clone().into_iter().filter(|path| !known.contains(path)) {
            let Some(id) = apps::named_in(&path) else { continue };
            // Only what somebody could have started: the rest is the desktop's own.
            let Some(entry) = self.entries.find(&id) else { continue };
            let (processor, memory) = self.uses(&format!("unit {path}"), &BTreeSet::from([path.clone()]), now);
            let unit = path.rsplit('/').next().unwrap_or_default();
            background.push(json!({ "unit": unit, "name": entry.name, "icon": entry.icon, "class": entry.id,
                "processor": (processor * 10.0).round() / 10.0, "memory": memory }));
        }
        out["background"] = json!(background);
        let parked = self.parked();
        let loads = self.loads(now);
        let cores: Vec<Value> = self
            .cores
            .all
            .iter()
            .map(|core| {
                let load = core.threads.iter().filter_map(|t| loads.get(t)).fold(0.0_f64, |most, load| most.max(*load));
                json!({ "id": core.id, "threads": core.threads, "fast": core.fast, "load": load.round(),
                    "parked": core.threads.iter().all(|t| parked.contains(t)) })
            })
            .collect();
        out["cores"] = json!({ "mixed": self.cores.mixed(), "byCache": self.cores.by_cache, "all": cores });
        out["memory"] = json!(self.ground.all_memory());
        out["battery"] = json!(self.battery);
        out["saver"] = json!(self.saver);
        out["restingFor"] = json!(self.resting_until.is_finite().then(|| (self.resting_until - time).max(0.0) as u64));
        out["settings"] = self.settings.all();
        self.memory_seen = self
            .apps
            .iter()
            .flat_map(|app| &app.units)
            .cloned()
            .collect::<Vec<_>>()
            .into_iter()
            .map(|unit| (unit.clone(), self.ground.memory(&unit)))
            .collect();
        self.what_is_kept(&mut out);
        out
    }

    fn loads(&mut self, now: f64) -> HashMap<u32, f64> {
        if now - self.loads_at >= 0.4 {
            let new = self.ground.loads();
            for (cpu, (busy, all)) in &new {
                if let Some((was_busy, was_all)) = self.load_before.get(cpu).filter(|(_, was)| was < all) {
                    self.load.insert(*cpu, busy.saturating_sub(*was_busy) as f64 * 100.0 / (all - was_all) as f64);
                }
            }
            (self.load_before, self.loads_at) = (new, now);
        }
        self.load.clone()
    }
}

pub fn level_name(level: Level) -> &'static str {
    match level {
        Level::Full => "full",
        Level::Slowed => "slowed",
        Level::Paused => "paused",
    }
}
