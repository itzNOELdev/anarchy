//! What is not as it was: the units that are frozen or were given cores and limits. It is
//! written down before a unit is touched and crossed out once it is seen to be let go, so
//! that whatever happens to this helper, the next start of it lets go of everything.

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
    /// There was a list, and what was on it can't be told.
    pub unreadable: bool,
}

pub fn folder() -> Result<PathBuf> {
    let dir = std::env::var_os("XDG_RUNTIME_DIR").context("there is no session: XDG_RUNTIME_DIR is not set")?;
    // One that minds a slice of its own, as the tests' do, keeps out of the real one's way.
    let own = std::env::var("REYNARD_BACKSTAGE_SLICE")
        .map(|slice| format!("-{}", slice.rsplit('/').next().unwrap_or_default()))
        .unwrap_or_default();
    let dir = PathBuf::from(dir).join(format!("reynard-backstage{own}"));
    fs::create_dir_all(&dir)?;
    Ok(dir)
}

impl Held {
    pub fn open(file: impl Into<PathBuf>) -> Result<Self> {
        let file = file.into();
        let mut entries = BTreeMap::new();
        let mut unreadable = false;
        if file.exists() {
            let text = fs::read(&file).unwrap_or_default();
            // It is replaced whole, so it can't be half a file. One that isn't ours is kept
            // for looking at rather than written over.
            match serde_json::from_slice::<Value>(&text) {
                Ok(Value::Object(kept)) => {
                    for (path, entry) in kept {
                        let is = |what: &str| entry[what].as_bool().unwrap_or(false);
                        let inode = entry["inode"].as_u64().unwrap_or(0);
                        entries.insert(path, Entry { inode, frozen: is("frozen"), limited: is("limited") });
                    }
                }
                _ => {
                    unreadable = true;
                    fs::rename(&file, file.with_extension("unreadable"))?;
                }
            }
        }
        Ok(Self { file, entries, unreadable })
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
    pub fn note(&mut self, path: &str, inode: u64, change: impl Fn(&mut Entry)) -> Result<()> {
        let mut entry = self.entries.get(path).filter(|e| e.inode == inode).cloned().unwrap_or_default();
        entry.inode = inode;
        change(&mut entry);
        if self.entries.get(path) == Some(&entry) {
            return Ok(());
        }
        let before = self.entries.insert(path.to_owned(), entry);
        self.save().inspect_err(|_| {
            // What isn't written down isn't done either.
            match before {
                Some(before) => self.entries.insert(path.to_owned(), before),
                None => self.entries.remove(path),
            };
        })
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

    pub fn all(&self) -> Vec<(String, Entry)> {
        self.entries.iter().map(|(path, entry)| (path.clone(), entry.clone())).collect()
    }

    pub fn get(&self, path: &str) -> Option<Entry> {
        self.entries.get(path).cloned()
    }

    /// It ended, so there is nothing to let go of.
    pub fn forget(&mut self, path: &str) -> Result<()> {
        if self.entries.remove(path).is_some() {
            self.save()?;
        }
        Ok(())
    }
}

pub fn is_gone(problem: &anyhow::Error) -> bool {
    let io = problem.root_cause().downcast_ref::<std::io::Error>();
    io.is_some_and(|io| matches!(io.raw_os_error(), Some(libc::ENOENT | libc::ENODEV | libc::ENOTDIR)))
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

    #[test]
    fn it_is_there_for_the_next_one() {
        let dir = tempfile::tempdir().unwrap();
        let list = dir.path().join("held.json");
        let mut held = Held::open(&list).unwrap();
        held.note("a.scope", 7, |e| e.frozen = true).unwrap();
        held.note("a.scope", 7, |e| e.limited = true).unwrap();
        held.note("b.scope", 8, |e| e.frozen = true).unwrap();
        held.cross_out("a.scope", |e| e.frozen = false).unwrap();
        held.forget("b.scope").unwrap();
        let entry = Entry { inode: 7, frozen: false, limited: true };
        assert_eq!(Held::open(&list).unwrap().all(), [("a.scope".to_owned(), entry)]);
        held.cross_out("a.scope", |e| e.limited = false).unwrap();
        assert!(Held::open(&list).unwrap().all().is_empty());
    }

    #[test]
    fn another_one_under_the_name_starts_anew() {
        let dir = tempfile::tempdir().unwrap();
        let mut held = Held::open(dir.path().join("held.json")).unwrap();
        held.note("a.scope", 7, |e| e.frozen = true).unwrap();
        held.note("a.scope", 9, |e| e.limited = true).unwrap();
        assert_eq!(held.all()[0].1, Entry { inode: 9, frozen: false, limited: true });
    }

    #[test]
    fn a_change_that_cannot_be_written_down_is_an_error() {
        let dir = tempfile::tempdir().unwrap();
        let mut held = Held::open(dir.path().join("gone/held.json")).unwrap();
        assert!(held.note("a.scope", 1, |e| e.frozen = true).is_err());
        assert!(held.all().is_empty());
    }

    #[test]
    fn a_list_that_is_not_one_is_put_aside() {
        let dir = tempfile::tempdir().unwrap();
        let list = dir.path().join("held.json");
        for broken in [&b"{\"a"[..], b"[]", b"", b"\xff\xfe"] {
            fs::write(&list, broken).unwrap();
            let held = Held::open(&list).unwrap();
            assert!(held.all().is_empty() && held.unreadable);
            assert!(!Held::open(&list).unwrap().unreadable);
            assert!(dir.path().join("held.unreadable").exists());
        }
    }
}
