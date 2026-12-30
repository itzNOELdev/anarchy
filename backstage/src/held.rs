//! What is not as it was: the units that are frozen or were given cores and limits. It is
//! written down before a unit is touched and crossed out once it is seen to be let go, so
//! that whatever happens to this helper, the next start of it lets go of everything.

use crate::unit::Unit;
use anyhow::{Context, Result};
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Entry {
    pub inode: u64,
    pub frozen: bool,
    pub limited: bool,
}

pub struct Held {
    file: PathBuf,
    entries: BTreeMap<String, Entry>,
}

/// What came of letting go of everything.
#[derive(Debug, Default, PartialEq)]
pub struct Recovered {
    pub let_go: Vec<String>,
    /// Still frozen or limited, although it was tried.
    pub stuck: Vec<String>,
}

pub fn folder() -> Result<PathBuf> {
    let dir = std::env::var_os("XDG_RUNTIME_DIR").context("there is no session: XDG_RUNTIME_DIR is not set")?;
    let dir = PathBuf::from(dir).join("anarchy-backstage");
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

impl Held {
    pub fn open(file: impl Into<PathBuf>) -> Result<Self> {
        let file = file.into();
        let mut entries = BTreeMap::new();
        if let Ok(text) = fs::read_to_string(&file) {
            // It is replaced whole, so it can't be half a file. One that isn't ours is kept
            // for looking at rather than written over.
            match serde_json::from_str::<Value>(&text) {
                Ok(Value::Object(kept)) => {
                    for (path, entry) in kept {
                        let is = |what: &str| entry[what].as_bool().unwrap_or(false);
                        let inode = entry["inode"].as_u64().unwrap_or(0);
                        entries.insert(path, Entry { inode, frozen: is("frozen"), limited: is("limited") });
                    }
                }
                _ => fs::rename(&file, file.with_extension("unreadable"))?,
            }
        }
        Ok(Self { file, entries })
    }

    fn save(&self) -> Result<()> {
        let all: serde_json::Map<String, Value> = self
            .entries
            .iter()
            .map(|(path, e)| (path.clone(), json!({ "inode": e.inode, "frozen": e.frozen, "limited": e.limited })))
            .collect();
        write_whole(&self.file, &Value::Object(all).to_string())
    }

    /// Before it is done.
    pub fn note(&mut self, unit: &Unit, change: impl Fn(&mut Entry)) -> Result<()> {
        let mut entry = self.entries.get(&unit.path).filter(|e| e.inode == unit.inode).cloned().unwrap_or_default();
        entry.inode = unit.inode;
        change(&mut entry);
        if self.entries.get(&unit.path) == Some(&entry) {
            return Ok(());
        }
        self.entries.insert(unit.path.clone(), entry);
        self.save()
    }

    /// After it is undone.
    pub fn cross_out(&mut self, path: &str, change: impl Fn(&mut Entry)) -> Result<()> {
        let Some(entry) = self.entries.get_mut(path) else { return Ok(()) };
        change(entry);
        if !entry.frozen && !entry.limited {
            self.entries.remove(path);
        }
        self.save()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    /// Lets go of everything on the list. `reset` takes a unit's cores and limits away.
    pub fn recover(
        &mut self,
        open: impl Fn(&str) -> Result<Unit>,
        reset: impl Fn(&str) -> Result<()>,
    ) -> Result<Recovered> {
        let mut out = Recovered::default();
        for (path, entry) in self.entries.clone() {
            // One that is gone, or another one under its name, was never held by us.
            let Some(unit) = open(&path).ok().filter(|unit| unit.inode == entry.inode) else {
                self.entries.remove(&path);
                continue;
            };
            let thawed = !entry.frozen || unit.thaw().is_ok() && !unit.is_held();
            let freed = !entry.limited || reset(unit.name()).is_ok();
            if thawed && freed {
                self.entries.remove(&path);
                out.let_go.push(path);
            } else {
                self.entries.insert(path.clone(), Entry { frozen: !thawed, limited: !freed, ..entry });
                out.stuck.push(path);
            }
        }
        self.save()?;
        Ok(out)
    }
}

/// Replaced in one go, so nobody ever reads half of it.
pub fn write_whole(file: &Path, text: &str) -> Result<()> {
    let new = file.with_extension("new");
    fs::write(&new, text).with_context(|| format!("{} can't be written", new.display()))?;
    fs::rename(&new, file)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use anyhow::bail;
    use std::cell::RefCell;

    /// Folders with the files a cgroup has.
    fn group(root: &Path, name: &str) -> Unit {
        fs::create_dir_all(root.join(name)).unwrap();
        fs::write(root.join(name).join("cgroup.freeze"), "0").unwrap();
        Unit::open_in(root, name).unwrap()
    }

    #[test]
    fn everything_on_the_list_is_let_go() {
        let dir = tempfile::tempdir().unwrap();
        let list = dir.path().join("held.json");
        let (a, b, c) = (group(dir.path(), "a.scope"), group(dir.path(), "b.scope"), group(dir.path(), "c.scope"));
        let mut held = Held::open(&list).unwrap();
        held.note(&a, |e| e.frozen = true).unwrap();
        a.freeze().unwrap();
        held.note(&b, |e| e.limited = true).unwrap();
        held.note(&c, |e| (e.frozen, e.limited) = (true, true)).unwrap();
        c.freeze().unwrap();
        // The helper is killed here, and c's app ends and another takes its name.
        drop(held);
        fs::rename(dir.path().join("c.scope"), dir.path().join("old")).unwrap();
        let other = group(dir.path(), "c.scope");
        other.freeze().unwrap();

        let reset = RefCell::new(Vec::new());
        let mut held = Held::open(&list).unwrap();
        let came = held
            .recover(
                |path| Unit::open_in(dir.path(), path),
                |name| {
                    reset.borrow_mut().push(name.to_owned());
                    Ok(())
                },
            )
            .unwrap();
        assert_eq!(came, Recovered { let_go: vec!["a.scope".into(), "b.scope".into()], stuck: vec![] });
        assert_eq!(*reset.borrow(), ["b.scope"]);
        assert!(!a.is_held());
        assert!(other.is_held(), "one that only has the name was touched");
        assert!(Held::open(&list).unwrap().is_empty());
    }

    #[test]
    fn what_could_not_be_let_go_stays_on_the_list() {
        let dir = tempfile::tempdir().unwrap();
        let list = dir.path().join("held.json");
        let a = group(dir.path(), "a.scope");
        let mut held = Held::open(&list).unwrap();
        held.note(&a, |e| (e.frozen, e.limited) = (true, true)).unwrap();
        let came = held.recover(|path| Unit::open_in(dir.path(), path), |_| bail!("no bus")).unwrap();
        assert_eq!(came.stuck, ["a.scope"]);
        let held = Held::open(&list).unwrap();
        assert_eq!(held.entries["a.scope"], Entry { inode: a.inode, frozen: false, limited: true });
    }

    #[test]
    fn a_list_that_is_not_one_is_put_aside() {
        let dir = tempfile::tempdir().unwrap();
        let list = dir.path().join("held.json");
        fs::write(&list, "{\"a").unwrap();
        assert!(Held::open(&list).unwrap().is_empty());
        assert!(dir.path().join("held.unreadable").exists());
    }
}
