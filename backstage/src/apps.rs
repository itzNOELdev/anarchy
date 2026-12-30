//! Which windows, processes and units are one app. What is one app is paused, slowed and
//! limited as one, so this must never take in what isn't its own.

use crate::hypr::Window;
use crate::procs::Processes;
use std::collections::{BTreeMap, BTreeSet};

#[derive(Debug, Clone, Default, PartialEq)]
pub struct App {
    /// The unit its first window's process is in, or its process where it has none.
    pub key: String,
    /// What most of its windows are.
    pub class: String,
    /// Its desktop entry, if it has one.
    pub id: String,
    pub windows: Vec<Window>,
    pub units: BTreeSet<String>,
    /// Something that isn't its own runs in one of its units.
    pub shared: bool,
    /// 1, or which of several copies it is.
    pub copy: usize,
    pub copies: usize,
}

impl App {
    pub fn shown(&self) -> bool {
        self.windows.iter().any(|window| window.shown)
    }

    /// What runs in a unit of its own, and not in one with the desktop, can be controlled.
    pub fn can_be_held(&self) -> bool {
        !self.units.is_empty()
    }
}

/// Sorts windows into apps. Only units under `slice` are ever taken as an app's.
pub fn group(windows: &[Window], processes: &Processes, slice: &str) -> Vec<App> {
    let within = format!("{slice}/");
    let mut apps: Vec<(App, BTreeSet<u32>, BTreeSet<String>)> = Vec::new();
    let mut trees: BTreeMap<u32, BTreeSet<u32>> = BTreeMap::new();
    for window in windows.iter().filter(|window| window.pid != 0) {
        let tree = trees.entry(window.pid).or_insert_with(|| processes.tree(window.pid)).clone();
        let own =
            processes.0.get(&window.pid).map(|process| process.unit.clone()).filter(|unit| unit.starts_with(&within));
        let units: BTreeSet<String> = match own {
            // Its helpers can be in units of their own, as a terminal's tabs and a browser's are.
            Some(_) => tree
                .iter()
                .filter_map(|pid| processes.0.get(pid))
                .map(|p| &p.unit)
                .filter(|u| u.starts_with(&within))
                .cloned()
                .collect(),
            None => BTreeSet::new(),
        };
        let key = own.clone().unwrap_or(format!("process {}", window.pid));
        let mut app = App { key, windows: vec![window.clone()], units, ..App::default() };
        let (mut pids, mut main) = (tree, BTreeSet::from_iter(own));
        // What shares a unit can only be held together.
        while let Some(at) =
            apps.iter().position(|(other, _, _)| other.key == app.key || !other.units.is_disjoint(&app.units))
        {
            let (other, its_pids, its_main) = apps.remove(at);
            app = App {
                key: other.key,
                windows: [other.windows, app.windows].concat(),
                units: &other.units | &app.units,
                ..App::default()
            };
            pids.extend(its_pids);
            main.extend(its_main);
        }
        apps.push((app, pids, main));
    }

    let mut out: Vec<App> = Vec::new();
    for (mut app, pids, main) in apps {
        // Everything in the unit it was started in is its own. In another, someone else's
        // process may have found a place, such as what a shell left running.
        let others = &app.units - &main;
        app.shared = processes.inside(&others).any(|(pid, _)| !pids.contains(&pid));
        let mut classes: BTreeMap<&str, usize> = BTreeMap::new();
        for window in &app.windows {
            *classes.entry(&window.class).or_default() += 1;
        }
        app.class = classes
            .into_iter()
            .rev()
            .max_by_key(|(_, count)| *count)
            .map(|(class, _)| class.to_owned())
            .unwrap_or_default();
        out.push(app);
    }
    let first = |app: &App| app.windows.iter().map(|w| w.workspace.parse().unwrap_or(u32::MAX)).min();
    out.sort_by(|a, b| (&a.class, first(a), &a.key).cmp(&(&b.class, first(b), &b.key)));
    for at in 0..out.len() {
        out[at].copies = out.iter().filter(|other| other.class == out[at].class).count();
        out[at].copy = out[..=at].iter().filter(|other| other.class == out[at].class).count();
    }
    out
}

/// The app a unit was started for, from its name: `app-Hyprland-helium-52225f41.scope`.
pub fn named_in(unit: &str) -> Option<String> {
    let name = unit.rsplit('/').next()?;
    let (name, kind) = name.rsplit_once('.')?;
    let rest = name.strip_prefix("app-")?;
    let rest = if kind == "service" { rest.split('@').next()? } else { rest.rsplit_once('-')?.0 };
    let id =
        ["Hyprland-", "flatpak-", "gnome-", "dbus-"].iter().find_map(|start| rest.strip_prefix(start)).unwrap_or(rest);
    // `\x2d` is how systemd writes a dash.
    let mut out = Vec::new();
    let mut left = id.as_bytes();
    while let Some((&first, rest)) = left.split_first() {
        let code = left
            .strip_prefix(b"\\x")
            .and_then(|hex| u8::from_str_radix(std::str::from_utf8(hex.get(..2)?).ok()?, 16).ok());
        (left, out) = match code {
            Some(code) => (&left[4..], [out, vec![code]].concat()),
            None => (rest, [out, vec![first]].concat()),
        };
    }
    String::from_utf8(out).ok().filter(|id| !id.is_empty())
}

#[cfg(test)]
pub mod tests {
    use super::*;
    use crate::dice::seeds;
    use crate::procs::tests::process;
    use std::collections::HashMap;

    pub fn window(address: &str, class: &str, pid: u32, shown: bool) -> Window {
        Window { address: address.into(), class: class.into(), pid, shown, workspace: "1".into(), ..Window::default() }
    }

    fn find<'a>(apps: &'a [App], class: &str) -> &'a App {
        apps.iter().find(|app| app.class == class).unwrap()
    }

    #[test]
    fn tabs_and_helpers_in_other_units_belong_to_their_app() {
        let processes = Processes(HashMap::from([
            (10, process(1, "ghostty", "app/term.scope")),
            (11, process(10, "fish", "app/tab1.scope")),
            (12, process(10, "fish", "app/tab2.scope")),
            (20, process(1, "helium", "app/chromium-20.scope")),
            (21, process(1, "crashpad", "app/chromium-20.scope")),
            (30, process(1, "game", "session/hyprland.service")),
        ]));
        let windows = [
            window("a", "ghostty", 10, true),
            window("b", "ghostty", 10, false),
            window("c", "helium", 20, false),
            window("d", "game", 30, false),
        ];
        let apps = group(&windows, &processes, "app");
        assert_eq!(apps.len(), 3);
        let ghostty = find(&apps, "ghostty");
        assert_eq!(ghostty.units.len(), 3);
        assert!(ghostty.shown() && !ghostty.shared && ghostty.windows.len() == 2);
        // Left behind by its app, but in the unit the app was started in.
        assert!(!find(&apps, "helium").shared);
        assert!(!find(&apps, "game").can_be_held(), "the desktop's own unit was taken for an app's");
    }

    #[test]
    fn what_a_shell_left_running_is_not_the_terminals() {
        let processes = Processes(HashMap::from([
            (10, process(1, "ghostty", "app/term.scope")),
            (11, process(10, "fish", "app/tab1.scope")),
            (12, process(1, "server", "app/tab1.scope")),
        ]));
        assert!(group(&[window("a", "ghostty", 10, false)], &processes, "app")[0].shared);
    }

    #[test]
    fn an_app_started_from_a_terminal_goes_with_it() {
        let processes = Processes(HashMap::from([
            (10, process(1, "ghostty", "app/term.scope")),
            (11, process(10, "fish", "app/tab1.scope")),
            (12, process(11, "mpv", "app/tab1.scope")),
        ]));
        let apps = group(&[window("a", "ghostty", 10, false), window("b", "mpv", 12, true)], &processes, "app");
        assert_eq!(apps.len(), 1);
        assert!(apps[0].shown());
    }

    #[test]
    fn copies_are_told_apart() {
        let processes = Processes(HashMap::from([
            (10, process(1, "kitty", "app/a.scope")),
            (20, process(1, "kitty", "app/b.scope")),
        ]));
        let apps = group(&[window("a", "kitty", 10, true), window("b", "kitty", 20, true)], &processes, "app");
        assert_eq!(apps.iter().map(|app| (app.copy, app.copies)).collect::<Vec<_>>(), [(1, 2), (2, 2)]);
    }

    #[test]
    fn the_app_in_a_units_name() {
        for (unit, id) in [
            ("a/app-Hyprland-xdg\\x2dterminal\\x2dexec-c1b7f55b.scope", "xdg-terminal-exec"),
            ("app-flatpak-com.visualstudio.code-12862222.scope", "com.visualstudio.code"),
            ("app-org.kde.kdeconnect@autostart.service", "org.kde.kdeconnect"),
            ("app-org.chromium.Chromium-9620.scope", "org.chromium.Chromium"),
        ] {
            assert_eq!(named_in(unit).as_deref(), Some(id));
        }
        assert_eq!(named_in("pipewire.service"), None);
        assert_eq!(named_in("app-x.scope"), None);
    }

    #[test]
    fn whatever_a_unit_is_called() {
        for mut dice in seeds(6000) {
            let unit = dice.mangled("app/app-Hyprland-com.visualstudio.code\\x2durl\\x2dhandler-52225f41.scope");
            assert!(named_in(&unit).is_none_or(|id| !id.is_empty()), "{unit}");
        }
        for odd in [
            "",
            "/",
            "app-",
            "app-.scope",
            "app-\\x.scope",
            "app-a\\x2-1.scope",
            "app-é\\x-1.scope",
            "app-a\\xff-1.scope",
        ] {
            named_in(odd);
        }
    }
}
