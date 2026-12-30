//! What apps are called and which icon they have, from their desktop entries.

use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Entry {
    pub id: String,
    pub name: String,
    pub icon: String,
    pub class: String,
    pub listed: bool,
}

#[derive(Default)]
pub struct Entries {
    all: Vec<Entry>,
    found: HashMap<String, Option<Entry>>,
    scanned: Option<std::time::Instant>,
}

fn folders() -> Vec<PathBuf> {
    let home = std::env::var("HOME").unwrap_or_default();
    let own =
        std::env::var("XDG_DATA_HOME").ok().filter(|dir| !dir.is_empty()).unwrap_or(format!("{home}/.local/share"));
    let shared = std::env::var("XDG_DATA_DIRS").ok().filter(|dirs| !dirs.is_empty());
    let shared = shared.unwrap_or("/usr/local/share:/usr/share".into());
    std::iter::once(own.as_str()).chain(shared.split(':')).map(|dir| PathBuf::from(dir).join("applications")).collect()
}

fn parse(id: &str, text: &str) -> Entry {
    let mut entry = Entry { id: id.to_owned(), listed: true, ..Entry::default() };
    let own =
        text.split("\n[").find(|part| part.trim_start_matches('[').starts_with("Desktop Entry]")).unwrap_or_default();
    for (key, value) in own.lines().filter_map(|line| line.split_once('=')) {
        match key.trim() {
            "Name" => entry.name = value.trim().to_owned(),
            "Icon" => entry.icon = value.trim().to_owned(),
            "StartupWMClass" => entry.class = value.trim().to_owned(),
            "NoDisplay" | "Hidden" if value.trim() == "true" => entry.listed = false,
            _ => {}
        }
    }
    entry
}

impl Entries {
    /// Only these are installed.
    #[cfg(test)]
    pub fn of(all: Vec<Entry>) -> Self {
        Self { all, found: HashMap::new(), scanned: Some(std::time::Instant::now()) }
    }

    fn scan(&mut self) {
        self.all.clear();
        for folder in folders() {
            for file in fs::read_dir(folder).into_iter().flatten().flatten() {
                let name = file.file_name().to_string_lossy().into_owned();
                let Some(id) = name.strip_suffix(".desktop") else { continue };
                // The first folder that has it decides.
                if !self.all.iter().any(|entry| entry.id == id)
                    && let Ok(text) = fs::read_to_string(file.path())
                {
                    self.all.push(parse(id, &text));
                }
            }
        }
    }

    /// By a window's class, or by the name in a unit.
    pub fn find(&mut self, class: &str) -> Option<Entry> {
        if let Some(known) = self.found.get(class) {
            return known.clone();
        }
        // Something new may have been installed since.
        if self.scanned.is_none_or(|then| then.elapsed().as_secs() > 30) {
            self.scan();
            self.scanned = Some(std::time::Instant::now());
        }
        let same = |a: &str| a.eq_ignore_ascii_case(class);
        let last = |a: &str| a.rsplit('.').next().is_some_and(same);
        let ways: [&dyn Fn(&Entry) -> bool; 4] =
            [&|e| e.id == class, &|e| same(&e.class), &|e| same(&e.id), &|e| e.id.contains('.') && last(&e.id)];
        let entry = ways.iter().find_map(|way| self.all.iter().find(|entry| way(entry)).cloned());
        self.found.insert(class.to_owned(), entry.clone());
        entry
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dice::seeds;

    #[test]
    fn only_its_own_part_counts() {
        let text = "[Desktop Entry]\nName=Files\nIcon=stash\nStartupWMClass=Stash\n\n[Desktop Action new]\nName=New window\nIcon=no\n";
        let entry = parse("stash", text);
        assert_eq!((entry.name.as_str(), entry.icon.as_str(), entry.class.as_str()), ("Files", "stash", "Stash"));
        assert!(entry.listed);
        assert!(!parse("x", "# first\n[Desktop Entry]\nNoDisplay=true\n").listed);
    }

    #[test]
    fn whatever_is_in_a_desktop_entry() {
        let text = "[Desktop Entry]\nName=Files\nIcon=stash\nStartupWMClass=Stash\nNoDisplay=true\n[Desktop Action new]\nName=No\n";
        for mut dice in seeds(4000) {
            let entry = parse("stash", &dice.mangled(text));
            assert_eq!(entry.id, "stash");
            assert!(!entry.name.contains('\n') && !entry.icon.contains('\n'));
        }
    }
}
