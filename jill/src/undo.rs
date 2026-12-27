//! Copies kept before a change, so the user can take a whole task back.

use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::fs;
use std::hash::{DefaultHasher, Hash, Hasher};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::process::Command;

/// Everything kept for undoing, together. The oldest tasks go first.
const LIMIT: u64 = 500 << 20;
/// A file larger than this is changed without a copy, and the card says so.
pub const FILE_LIMIT: u64 = 200 << 20;

/// What one task has changed, in order.
pub struct Undo {
    dir: PathBuf,
    steps: Vec<Value>,
}

fn mark(path: &Path) -> Option<String> {
    let mut file = fs::File::open(path).ok()?;
    let mut hash = DefaultHasher::new();
    let mut part = vec![0; 1 << 16];
    loop {
        match file.read(&mut part).ok()? {
            0 => return Some(format!("{:016x}", hash.finish())),
            n => part[..n].hash(&mut hash),
        }
    }
}

fn exists(path: &Path) -> bool {
    path.symlink_metadata().is_ok()
}

/// Writes a file whole or not at all, keeping the permissions of the one it replaces.
pub fn write_whole(path: &Path, content: &[u8]) -> Result<()> {
    let dir = path.parent().context("no folder")?;
    let name = path.file_name().context("no name")?.to_string_lossy().into_owned();
    let temporary = dir.join(format!(".{name}.jill-{}", std::process::id()));
    let result = (|| {
        let mut file = fs::OpenOptions::new().write(true).create_new(true).open(&temporary)?;
        file.write_all(content)?;
        if let Ok(old) = fs::metadata(path) {
            file.set_permissions(old.permissions())?;
        }
        file.sync_all()?;
        fs::rename(&temporary, path)
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temporary);
    }
    Ok(result?)
}

impl Undo {
    pub fn new(root: &Path, task: i64) -> Self {
        Self { dir: root.join(task.to_string()), steps: vec![] }
    }

    pub fn load(root: &Path, task: i64) -> Result<Self> {
        let dir = root.join(task.to_string());
        let steps = serde_json::from_slice(&fs::read(dir.join("steps.json"))?)?;
        Ok(Self { dir, steps })
    }

    /// Whether anything in it can be taken back.
    pub fn helps(&self) -> bool {
        self.steps.iter().any(|s| s["kind"] != "beyond")
    }

    fn add(&mut self, step: Value) -> Result<()> {
        self.steps.push(step);
        fs::create_dir_all(&self.dir)?;
        write_whole(&self.dir.join("steps.json"), &serde_json::to_vec(&self.steps)?)
    }

    /// Keeps a copy of a file about to be changed. `None` means it is too
    /// large to keep, so the change cannot be undone.
    pub fn keep(&self, path: &Path) -> Result<Option<Value>> {
        if !exists(path) {
            return Ok(Some(json!({"was": "missing"})));
        }
        let about = fs::metadata(path)?;
        if !about.is_file() {
            bail!("{} is not a file", path.display());
        }
        if about.len() > FILE_LIMIT {
            return Ok(None);
        }
        fs::create_dir_all(&self.dir)?;
        let copy = (0..).map(|n| self.dir.join(format!("{n}"))).find(|p| !p.exists()).unwrap();
        fs::copy(path, &copy)?;
        Ok(Some(json!({"was": "file", "copy": copy.file_name().unwrap().to_string_lossy()})))
    }

    pub fn changed(&mut self, path: &Path, kept: Value) -> Result<()> {
        self.add(json!({"kind": "changed", "path": path, "kept": kept, "after": mark(path)}))
    }

    /// The same, for a file whose old content was read before a command ran.
    pub fn changed_from(&mut self, path: &Path, old: &[u8]) -> Result<()> {
        fs::create_dir_all(&self.dir)?;
        let copy = (0..).map(|n| self.dir.join(format!("{n}"))).find(|p| !p.exists()).unwrap();
        fs::write(&copy, old)?;
        self.changed(path, json!({"was": "file", "copy": copy.file_name().unwrap().to_string_lossy()}))
    }

    pub fn moved(&mut self, from: &Path, to: &Path) -> Result<()> {
        self.add(json!({"kind": "moved", "from": from, "to": to}))
    }

    pub fn trashed(&mut self, from: &Path, note: &Path) -> Result<()> {
        self.add(json!({"kind": "trashed", "from": from, "note": note}))
    }

    /// A command that puts a setting back, such as the last theme.
    pub fn setting(&mut self, back: &[&str]) -> Result<()> {
        self.add(json!({"kind": "setting", "back": back}))
    }

    /// Something happened that no copy covers. It is named when undoing.
    pub fn beyond(&mut self, what: &str) -> Result<()> {
        self.add(json!({"kind": "beyond", "what": what}))
    }

    /// Takes everything back, newest first, and says what happened to each.
    /// A file the user has changed since is left alone.
    pub fn run(&mut self) -> Result<(usize, Vec<String>)> {
        let (mut done, mut left) = (0, vec![]);
        while let Some(step) = self.steps.pop() {
            match self.back(&step) {
                Ok(()) => done += 1,
                Err(why) => left.push(format!("{why:#}")),
            }
            write_whole(&self.dir.join("steps.json"), &serde_json::to_vec(&self.steps)?)?;
        }
        let _ = fs::remove_dir_all(&self.dir);
        Ok((done, left))
    }

    fn back(&self, step: &Value) -> Result<()> {
        let path = |key: &str| PathBuf::from(step[key].as_str().unwrap_or_default());
        match step["kind"].as_str() {
            Some("changed") => {
                let path = path("path");
                if mark(&path) != step["after"].as_str().map(str::to_owned) {
                    bail!("{} has changed since, so I left it", path.display());
                }
                if step["kept"]["was"] == "missing" {
                    fs::remove_file(&path)?;
                } else {
                    write_whole(&path, &fs::read(self.dir.join(step["kept"]["copy"].as_str().context("no copy")?))?)?;
                }
            }
            Some("moved") => {
                let (from, to) = (path("from"), path("to"));
                if exists(&from) {
                    bail!("{} exists again, so I left {} where it is", from.display(), to.display());
                }
                if let Some(folder) = from.parent() {
                    fs::create_dir_all(folder)?;
                }
                move_path(&to, &from).with_context(|| format!("couldn't move {} back", to.display()))?;
            }
            Some("trashed") => {
                let from = path("from");
                if exists(&from) {
                    bail!("{} exists again, so its old copy is still in the Trash", from.display());
                }
                let note = path("note");
                let kept = trashed_file(&note).filter(|f| exists(f) && note_path(&note).as_ref() == Some(&from));
                let kept = kept.with_context(|| format!("{} is no longer in the Trash", from.display()))?;
                if let Some(folder) = from.parent() {
                    fs::create_dir_all(folder)?;
                }
                move_path(&kept, &from).with_context(|| format!("couldn't bring {} back", from.display()))?;
                let _ = fs::remove_file(note);
            }
            Some("setting") => {
                let words: Vec<&str> =
                    step["back"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
                let (name, args) = words.split_first().context("no command")?;
                if !Command::new(name).args(args).output()?.status.success() {
                    bail!("{} didn't work", words.join(" "));
                }
            }
            _ => bail!("Not undone: {}", step["what"].as_str().unwrap_or("something")),
        }
        Ok(())
    }
}

/// Moves without ever replacing what is already there, across drives too.
pub fn move_path(from: &Path, to: &Path) -> Result<()> {
    if exists(to) {
        bail!("{} already exists", to.display());
    }
    match fs::rename(from, to) {
        Err(e) if e.kind() == std::io::ErrorKind::CrossesDevices => {
            let ran =
                Command::new("mv").args(["--no-clobber", "--no-target-directory", "--"]).args([from, to]).output()?;
            if !ran.status.success() || exists(from) {
                bail!("{}", String::from_utf8_lossy(&ran.stderr).trim());
            }
            Ok(())
        }
        other => Ok(other?),
    }
}

/// Where the note beside a thing in the Trash says it came from.
fn note_path(note: &Path) -> Option<PathBuf> {
    let text = fs::read_to_string(note).ok()?;
    let written = text.lines().find_map(|l| l.strip_prefix("Path="))?;
    let (mut bytes, mut rest) = (vec![], written.bytes());
    while let Some(b) = rest.next() {
        bytes.push(if b == b'%' {
            u8::from_str_radix(std::str::from_utf8(&[rest.next()?, rest.next()?]).ok()?, 16).ok()?
        } else {
            b
        });
    }
    use std::os::unix::ffi::OsStringExt;
    let path = PathBuf::from(std::ffi::OsString::from_vec(bytes));
    // On other drives it is written from the top of that drive, which holds
    // the Trash folder: <top>/.Trash-1000/info or <top>/.Trash/1000/info.
    let trash = note.parent()?.parent()?;
    let top = if trash.parent()?.file_name().is_some_and(|n| n == ".Trash") {
        trash.parent()?.parent()?
    } else {
        trash.parent()?
    };
    Some(if path.is_absolute() { path } else { top.join(path) })
}

fn trashed_file(note: &Path) -> Option<PathBuf> {
    Some(note.parent()?.parent()?.join("files").join(note.file_stem()?))
}

/// The notes of everything in the Trash folders a path could go to.
fn notes(path: &Path) -> Vec<PathBuf> {
    // SAFETY: only reads the user's number.
    let user = unsafe { libc::getuid() };
    let home = std::env::var_os("XDG_DATA_HOME")
        .filter(|d| Path::new(d).is_absolute())
        .map(PathBuf::from)
        .or_else(|| Some(PathBuf::from(std::env::var_os("HOME")?).join(".local/share")));
    let mut folders: Vec<PathBuf> = home.into_iter().map(|h| h.join("Trash")).collect();
    folders.extend(
        path.ancestors().flat_map(|top| [top.join(format!(".Trash-{user}")), top.join(format!(".Trash/{user}"))]),
    );
    folders
        .iter()
        .flat_map(|f| fs::read_dir(f.join("info")).into_iter().flatten().flatten())
        .map(|e| e.path())
        .filter(|p| p.extension().is_some_and(|e| e == "trashinfo"))
        .collect()
}

/// Moves one thing to the Trash and returns the note beside it there, or
/// nothing if it went but cannot be found again.
pub fn trash(path: &Path) -> Result<Option<PathBuf>> {
    let before = notes(path);
    let ran = Command::new("gio").args(["trash", "--"]).arg(path).output()?;
    if !ran.status.success() {
        bail!("{}", String::from_utf8_lossy(&ran.stderr).trim());
    }
    Ok(notes(path).into_iter().find(|n| !before.contains(n) && note_path(n).as_deref() == Some(path)))
}

fn size(dir: &Path) -> u64 {
    fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| e.metadata().ok()).map(|m| m.len()).sum()
}

/// Drops the oldest tasks until what is left fits the limit.
pub fn trim(root: &Path) {
    let mut tasks: Vec<(i64, PathBuf)> = fs::read_dir(root)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| Some((e.file_name().to_str()?.parse().ok()?, e.path())))
        .collect();
    tasks.sort();
    let mut total: u64 = tasks.iter().map(|t| size(&t.1)).sum();
    for (_, dir) in tasks {
        if total <= LIMIT {
            return;
        }
        total -= size(&dir);
        let _ = fs::remove_dir_all(dir);
    }
}

/// Removes all saved undo copies.
pub fn clear(root: &Path) -> Result<()> {
    match fs::remove_dir_all(root) {
        Ok(()) => Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(e) => Err(e.into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_task_is_taken_back_newest_first() {
        let dir = tempfile::tempdir().unwrap();
        let (a, b, new) = (dir.path().join("a"), dir.path().join("b"), dir.path().join("new"));
        fs::write(&a, "one").unwrap();
        let mut undo = Undo::new(&dir.path().join("undo"), 7);
        for text in ["two", "three"] {
            let kept = undo.keep(&a).unwrap().unwrap();
            write_whole(&a, text.as_bytes()).unwrap();
            undo.changed(&a, kept).unwrap();
        }
        move_path(&a, &b).unwrap();
        undo.moved(&a, &b).unwrap();
        let kept = undo.keep(&new).unwrap().unwrap();
        write_whole(&new, b"x").unwrap();
        undo.changed(&new, kept).unwrap();
        undo.beyond("mkdir x").unwrap();

        let mut undo = Undo::load(&dir.path().join("undo"), 7).unwrap();
        let (done, left) = undo.run().unwrap();
        assert_eq!((done, left), (4, vec!["Not undone: mkdir x".to_owned()]));
        assert_eq!(fs::read_to_string(&a).unwrap(), "one");
        assert!(!new.exists() && !b.exists());
    }

    #[test]
    fn the_trash_gives_back_the_right_one() {
        let dir = tempfile::tempdir_in(std::env::var("HOME").unwrap()).unwrap();
        let path = dir.path().canonicalize().unwrap().join("a b%é.txt");
        let mut undo = Undo::new(&dir.path().join("undo"), 1);
        fs::write(&path, "older").unwrap();
        trash(&path).unwrap().unwrap();
        fs::write(&path, "newer").unwrap();
        let note = trash(&path).unwrap().unwrap();
        undo.trashed(&path, &note).unwrap();
        assert!(!path.exists());
        assert_eq!(undo.run().unwrap(), (1, vec![]));
        assert_eq!(fs::read_to_string(&path).unwrap(), "newer");
        assert!(!note.exists());
    }

    #[test]
    fn what_the_user_changed_since_is_left_alone() {
        let dir = tempfile::tempdir().unwrap();
        let (a, b) = (dir.path().join("a"), dir.path().join("b"));
        fs::write(&a, "one").unwrap();
        let mut undo = Undo::new(&dir.path().join("undo"), 1);
        let kept = undo.keep(&a).unwrap().unwrap();
        write_whole(&a, b"two").unwrap();
        undo.changed(&a, kept).unwrap();
        fs::write(&a, "mine").unwrap();
        undo.moved(&a, &b).unwrap();
        fs::write(&b, "moved").unwrap();
        let (done, left) = undo.run().unwrap();
        assert_eq!((done, left.len()), (0, 2));
        assert_eq!(fs::read_to_string(&a).unwrap(), "mine");
        assert!(move_path(&a, &b).is_err());
        assert_eq!(fs::read_to_string(&b).unwrap(), "moved");
    }
}
