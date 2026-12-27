//! What Jill remembers, and what she has done, in two SQLite files.

use anyhow::{Context, Result, bail};
use rusqlite::{Connection, OptionalExtension, params};
use serde_json::{Value, json};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

/// The kinds of memory there are; the table refuses any other.
pub const KINDS: &[&str] = &["preference", "person", "place", "routine", "fact"];

const DAY: i64 = 86_400;
const BACKUPS: usize = 7;

const MEMORY: &str = "
CREATE TABLE IF NOT EXISTS memories (
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('preference','person','place','routine','fact')),
  text TEXT NOT NULL CHECK (length(text) BETWEEN 1 AND 500),
  agent TEXT NOT NULL,
  task INTEGER,
  reason TEXT NOT NULL,
  made INTEGER NOT NULL,
  replaces INTEGER UNIQUE REFERENCES memories(id)
);
-- A row here opens deletion of that one memory, for the user's own request.
CREATE TABLE IF NOT EXISTS leaving (id INTEGER PRIMARY KEY);
CREATE TABLE IF NOT EXISTS log (made INTEGER NOT NULL, what TEXT NOT NULL, memory INTEGER NOT NULL);
CREATE TRIGGER IF NOT EXISTS memories_keep BEFORE UPDATE ON memories
  WHEN NOT (NEW.id IS OLD.id AND NEW.kind IS OLD.kind AND NEW.text IS OLD.text AND NEW.agent IS OLD.agent AND NEW.task IS OLD.task
    AND NEW.reason IS OLD.reason AND NEW.made IS OLD.made AND NEW.replaces IS NULL AND OLD.replaces IN (SELECT id FROM leaving))
  BEGIN SELECT RAISE(ABORT, 'a memory is never changed'); END;
CREATE TRIGGER IF NOT EXISTS memories_stay BEFORE DELETE ON memories
  WHEN OLD.id NOT IN (SELECT id FROM leaving)
  BEGIN SELECT RAISE(ABORT, 'only the user deletes a memory'); END;
CREATE TRIGGER IF NOT EXISTS log_keep BEFORE UPDATE ON log BEGIN SELECT RAISE(ABORT, 'the log is never changed'); END;
CREATE TRIGGER IF NOT EXISTS log_stay BEFORE DELETE ON log BEGIN SELECT RAISE(ABORT, 'the log is never changed'); END;
";

const HISTORY: &str = "
CREATE TABLE IF NOT EXISTS tasks (
  id INTEGER PRIMARY KEY, made INTEGER NOT NULL, agent TEXT NOT NULL, asked TEXT NOT NULL,
  ended TEXT NOT NULL DEFAULT 'running', answer TEXT NOT NULL DEFAULT '',
  -- The conversation, by its first task, and the request as the card showed it.
  chat INTEGER NOT NULL, turn TEXT
);
CREATE INDEX IF NOT EXISTS tasks_chat ON tasks(chat);
CREATE TABLE IF NOT EXISTS actions (
  task INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, made INTEGER NOT NULL,
  what TEXT NOT NULL, level TEXT NOT NULL, answer TEXT NOT NULL, result TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS actions_task ON actions(task);
";

pub fn now() -> i64 {
    SystemTime::now().duration_since(UNIX_EPOCH).map_or(0, |d| d.as_secs() as i64)
}

pub(crate) fn open(path: &Path, tables: &str) -> Result<Connection> {
    let db = Connection::open(path)?;
    use std::os::unix::fs::PermissionsExt;
    fs::set_permissions(path, fs::Permissions::from_mode(0o600))?;
    // What is deleted is overwritten too, and does not linger in the file.
    db.execute_batch("PRAGMA secure_delete = ON; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 3000;")?;
    let sound: String = db.query_row("PRAGMA quick_check", [], |r| r.get(0))?;
    if sound != "ok" {
        bail!("{} is damaged: {sound}", path.display());
    }
    db.execute_batch(tables)?;
    Ok(db)
}

pub struct Memory {
    db: Connection,
    backups: PathBuf,
}

#[derive(Debug, Clone, PartialEq)]
pub struct Fact {
    pub id: i64,
    pub kind: String,
    pub text: String,
}

#[derive(Debug, Clone, PartialEq)]
pub struct MemoryEntry {
    pub id: i64,
    pub kind: String,
    pub text: String,
    pub agent: String,
    pub reason: String,
    pub made: i64,
}

impl MemoryEntry {
    pub fn to_json(&self) -> Value {
        json!({
            "id": self.id,
            "kind": self.kind,
            "text": self.text,
            "agent": self.agent,
            "reason": self.reason,
            "made": self.made,
        })
    }
}

impl Memory {
    pub fn open(root: &Path) -> Result<Self> {
        let memory = Self { db: open(&root.join("memory.db"), MEMORY)?, backups: root.join("backups") };
        memory.back_up()?;
        Ok(memory)
    }

    /// Opens an existing memory store without creating it or making a backup.
    pub fn open_existing(root: &Path) -> Result<Option<Self>> {
        let path = root.join("memory.db");
        if !path.exists() {
            return Ok(None);
        }
        Ok(Some(Self { db: open(&path, MEMORY)?, backups: root.join("backups") }))
    }

    /// One copy a day, made only once the file has passed its check.
    fn back_up(&self) -> Result<()> {
        fs::create_dir_all(&self.backups)?;
        let today = self.backups.join(format!("memory-{}.db", now() / DAY));
        if !today.exists() {
            self.db.execute("VACUUM INTO ?1", [today.to_string_lossy()])?;
            use std::os::unix::fs::PermissionsExt;
            fs::set_permissions(&today, fs::Permissions::from_mode(0o600))?;
        }
        let mut copies = self.copies();
        copies.sort();
        for old in copies.iter().rev().skip(BACKUPS) {
            let _ = fs::remove_file(old);
        }
        Ok(())
    }

    fn copies(&self) -> Vec<PathBuf> {
        fs::read_dir(&self.backups)
            .into_iter()
            .flatten()
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|e| e == "db"))
            .collect()
    }

    /// Saves a fact, in place of an older one if it names it. The older one
    /// stays in the file, linked, and is no longer used.
    pub fn remember(
        &mut self,
        kind: &str,
        text: &str,
        agent: &str,
        task: i64,
        reason: &str,
        replaces: Option<i64>,
    ) -> Result<i64> {
        let text = text.trim();
        if secret(text) {
            bail!("That looks like a password, a key or a card number, and Jill never saves those.");
        }
        if !KINDS.contains(&kind) {
            bail!("The kind must be one of: {}.", KINDS.join(", "));
        }
        if let Some(same) = self.current()?.into_iter().find(|f| f.text.eq_ignore_ascii_case(text)) {
            return Ok(same.id);
        }
        if let Some(old) = replaces
            && !self.current()?.iter().any(|f| f.id == old)
        {
            bail!("There is no current memory with the number {old}.");
        }
        let change = self.db.transaction()?;
        change.execute(
            "INSERT INTO memories (kind, text, agent, task, reason, made, replaces) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
            params![kind, text, agent, task, reason, now(), replaces],
        )?;
        let id = change.last_insert_rowid();
        change.execute("INSERT INTO log VALUES (?1, 'saved', ?2)", params![now(), id])?;
        change.commit()?;
        Ok(id)
    }

    /// Every fact that nothing has replaced.
    pub fn current(&self) -> Result<Vec<Fact>> {
        let mut read = self.db.prepare("SELECT id, kind, text FROM memories WHERE id NOT IN (SELECT replaces FROM memories WHERE replaces IS NOT NULL) ORDER BY id")?;
        let rows = read.query_map([], |r| Ok(Fact { id: r.get(0)?, kind: r.get(1)?, text: r.get(2)? }))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// Every current memory with its source and date, newest first.
    pub fn entries(&self) -> Result<Vec<MemoryEntry>> {
        let mut read = self.db.prepare(
            "SELECT id, kind, text, agent, reason, made FROM memories WHERE id NOT IN (SELECT replaces FROM memories WHERE replaces IS NOT NULL) ORDER BY made DESC, id DESC",
        )?;
        let rows = read.query_map([], |r| {
            Ok(MemoryEntry {
                id: r.get(0)?,
                kind: r.get(1)?,
                text: r.get(2)?,
                agent: r.get(3)?,
                reason: r.get(4)?,
                made: r.get(5)?,
            })
        })?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// The facts that share the most words with a request, best first.
    pub fn recall(&self, request: &str, most: usize) -> Result<Vec<Fact>> {
        let wanted = words(request);
        let mut found: Vec<(usize, Fact)> = self
            .current()?
            .into_iter()
            .map(|f| (words(&f.text).iter().filter(|w| wanted.contains(w)).count(), f))
            .filter(|(shared, _)| *shared > 0)
            .collect();
        found.sort_by(|a, b| b.0.cmp(&a.0).then(b.1.id.cmp(&a.1.id)));
        Ok(found.into_iter().take(most).map(|f| f.1).collect())
    }

    /// The user's own deletion: the facts, everything they replaced, and their
    /// copies in the backups. The log keeps that it happened, not the text.
    /// All of them exist, or none is deleted.
    pub fn forget_many(&mut self, ids: &[i64]) -> Result<()> {
        if ids.is_empty() {
            bail!("Give at least one memory number to delete.");
        }
        let mut chain = vec![];
        for &id in ids {
            let mut at = Some(id);
            let mut found = false;
            while let Some(one) = at {
                let older: Option<Option<i64>> =
                    self.db.query_row("SELECT replaces FROM memories WHERE id = ?1", [one], |r| r.get(0)).optional()?;
                let Some(older) = older else { break };
                found = true;
                if !chain.contains(&one) {
                    chain.push(one);
                }
                at = older;
            }
            if !found {
                bail!("There is no memory with the number {id}.");
            }
        }
        self.forget_chain(&chain)
    }

    /// Deletes every saved memory and cleans its copies from the backups.
    pub fn clear(&mut self) -> Result<usize> {
        let ids: Vec<i64> = {
            let mut read = self.db.prepare("SELECT id FROM memories ORDER BY id")?;
            let mapped = read.query_map([], |r| r.get(0))?;
            mapped.collect::<rusqlite::Result<_>>()?
        };
        if ids.is_empty() {
            for copy in self.copies() {
                let _ = fs::remove_file(&copy);
            }
            return Ok(0);
        }
        let count = ids.len();
        self.forget_chain(&ids)?;
        Ok(count)
    }

    fn forget_chain(&mut self, chain: &[i64]) -> Result<()> {
        delete(&mut self.db, chain)?;
        for one in chain {
            self.db.execute("INSERT INTO log VALUES (?1, 'deleted', ?2)", params![now(), one])?;
        }
        for copy in self.copies() {
            let cleaned = open(&copy, MEMORY).and_then(|mut db| delete(&mut db, chain));
            if cleaned.is_err() {
                // A copy that cannot be cleaned must not keep the text.
                fs::remove_file(&copy).with_context(|| format!("couldn't clean {}", copy.display()))?;
            }
        }
        Ok(())
    }

    /// Writes all current memories as Markdown, whole or not at all, refusing to overwrite.
    pub fn export_markdown(&self, path: &Path) -> Result<usize> {
        let rows: Vec<(String, String, String, String)> = {
            let mut read = self.db.prepare(
                "SELECT kind, text, agent, strftime('%Y-%m-%d', made, 'unixepoch', 'localtime') FROM memories WHERE id NOT IN (SELECT replaces FROM memories WHERE replaces IS NOT NULL) ORDER BY made DESC, id DESC",
            )?;
            let mapped = read.query_map([], |r| {
                Ok((r.get(0)?, r.get(1)?, r.get(2)?, r.get::<_, Option<String>>(3)?.unwrap_or_default()))
            })?;
            mapped.collect::<rusqlite::Result<_>>()?
        };
        write_markdown_export(path, &rows)?;
        Ok(rows.len())
    }
}

/// Removes stray backup files when memory.db is absent.
pub fn clear_backups(root: &Path) {
    if let Ok(entries) = fs::read_dir(root.join("backups")) {
        for entry in entries.flatten() {
            let p = entry.path();
            if p.extension().is_some_and(|e| e == "db") {
                let _ = fs::remove_file(p);
            }
        }
    }
}

/// Writes exported Markdown whole or not at all, refusing to overwrite any existing entry.
pub fn write_markdown_export(path: &Path, rows: &[(String, String, String, String)]) -> Result<()> {
    if path.symlink_metadata().is_ok() {
        bail!("{} already exists.", path.display());
    }
    let mut out = String::from("# Jill's memory\n\n");
    if rows.is_empty() {
        out.push_str("Nothing remembered yet.\n");
    } else {
        for (kind, text, agent, date) in rows {
            let flat = text.replace(['\r', '\n'], " ");
            out.push_str(&format!("- **{kind}** ({agent}, {date}): {flat}\n"));
        }
    }
    let dir = path.parent().filter(|p| !p.as_os_str().is_empty()).unwrap_or(Path::new("."));
    let name = path.file_name().context("no file name")?.to_string_lossy();
    let tmp = dir.join(format!(".{name}.jill-export-{}", std::process::id()));
    let mut file = fs::OpenOptions::new().write(true).create_new(true).open(&tmp)?;
    let result = (|| -> Result<()> {
        use std::io::Write;
        use std::os::unix::fs::PermissionsExt;
        file.set_permissions(fs::Permissions::from_mode(0o600))?;
        file.write_all(out.as_bytes())?;
        file.sync_all()?;
        drop(file);
        // hard_link fails atomically if path appeared in the meantime.
        fs::hard_link(&tmp, path).with_context(|| {
            if path.symlink_metadata().is_ok() {
                format!("{} already exists", path.display())
            } else {
                format!("couldn't write {}", path.display())
            }
        })?;
        Ok(())
    })();
    let _ = fs::remove_file(&tmp);
    result
}

fn delete(db: &mut Connection, ids: &[i64]) -> Result<()> {
    let change = db.transaction()?;
    for id in ids {
        change.execute("INSERT INTO leaving VALUES (?1)", [id])?;
    }
    for id in ids {
        change.execute("UPDATE memories SET replaces = NULL WHERE replaces = ?1", [id])?;
        change.execute("DELETE FROM memories WHERE id = ?1", [id])?;
    }
    change.execute("DELETE FROM leaving", [])?;
    change.commit()?;
    db.execute_batch("VACUUM")?;
    Ok(())
}

fn words(text: &str) -> Vec<String> {
    const COMMON: &[&str] = &[
        "the", "and", "for", "you", "that", "this", "with", "are", "was", "what", "how", "can", "please", "all",
        "from", "have", "has", "not", "but", "user", "users",
    ];
    let mut all: Vec<String> = text
        .split(|c: char| !c.is_alphanumeric())
        .map(str::to_lowercase)
        .filter(|w| w.chars().count() > 2 && !COMMON.contains(&w.as_str()))
        .map(|w| if w.len() > 4 { w.strip_suffix('s').map(str::to_owned).unwrap_or(w) } else { w })
        .collect();
    all.sort();
    all.dedup();
    all
}

/// Whether text looks like a password, a key or a card number.
pub fn secret(text: &str) -> bool {
    let low = text.to_lowercase();
    if low.contains("-----begin") {
        return true;
    }
    if [
        "password",
        "passphrase",
        "passcode",
        "passwd",
        "api key",
        "secret key",
        "private key",
        "recovery key",
        "recovery code",
        "seed phrase",
        "pin is",
        "pin code",
        "cvv",
        "token is",
    ]
    .iter()
    .any(|w| low.contains(w))
    {
        return true;
    }
    // Card and account numbers: a run of 12 to 19 digits, spaces and dashes aside.
    let digits: String = text.chars().filter(|c| !matches!(c, ' ' | '-')).collect();
    if digits.split(|c: char| !c.is_ascii_digit()).any(|run| (12..=19).contains(&run.len())) {
        return true;
    }
    text.split(|c: char| c.is_whitespace() || matches!(c, '"' | '\'' | ',' | '=')).any(|w| {
        let known = [
            "sk-",
            "pk_",
            "sk_",
            "ghp_",
            "gho_",
            "github_pat_",
            "glpat-",
            "xoxb-",
            "xoxp-",
            "AKIA",
            "AIza",
            "eyJ",
            "hf_",
            "npm_",
        ];
        let mixed = w.chars().any(|c| c.is_ascii_digit())
            && w.chars().any(|c| c.is_ascii_lowercase())
            && w.chars().any(|c| c.is_ascii_uppercase());
        (known.iter().any(|k| w.starts_with(k)) && w.len() > 12)
            || (w.len() >= 20 && mixed && !w.contains('/') && !w.contains('.'))
    })
}

pub struct History {
    db: Connection,
}

impl History {
    pub fn open(root: &Path, days: i64) -> Result<Self> {
        let db = open(&root.join("history.db"), HISTORY)?;
        // A conversation leaves as a whole, once nothing in it is recent.
        if days > 0 {
            db.execute(
                "DELETE FROM tasks WHERE chat IN (SELECT chat FROM tasks GROUP BY chat HAVING max(made) < ?1)",
                [now() - days * DAY],
            )?;
        }
        db.execute("UPDATE tasks SET ended = 'interrupted' WHERE ended = 'running'", [])?;
        Ok(Self { db })
    }

    /// Opens an existing history database without pruning or interrupting running tasks.
    pub fn open_existing(root: &Path) -> Result<Option<Self>> {
        let path = root.join("history.db");
        if !path.exists() {
            return Ok(None);
        }
        Ok(Some(Self { db: open(&path, HISTORY)? }))
    }

    /// Deletes every conversation and action log from history.
    pub fn clear(&self) -> Result<()> {
        let change = self.db.unchecked_transaction()?;
        change.execute("DELETE FROM actions", [])?;
        change.execute("DELETE FROM tasks", [])?;
        change.commit()?;
        self.db.execute_batch("VACUUM")?;
        Ok(())
    }

    /// Begins a task in a conversation, or in a new one, which takes its number.
    pub fn start(&self, agent: &str, asked: &str, chat: Option<i64>) -> Result<i64> {
        self.db.execute(
            "INSERT INTO tasks (made, agent, asked, chat) VALUES (?1, ?2, ?3, coalesce(?4, (SELECT coalesce(max(id), 0) + 1 FROM tasks)))",
            params![now(), agent, asked, chat],
        )?;
        Ok(self.db.last_insert_rowid())
    }

    /// The conversations, latest first, each with what was asked in it.
    pub fn chats(&self) -> Result<Vec<Value>> {
        let mut read = self.db.prepare(
            "SELECT chat, max(made), count(*), substr(group_concat(asked, char(10) ORDER BY id), 1, 2000) FROM tasks GROUP BY chat ORDER BY max(made) DESC, chat DESC LIMIT 500",
        )?;
        let rows = read.query_map([], |r| {
            Ok(json!({"id": r.get::<_, i64>(0)?, "made": r.get::<_, i64>(1)?, "turns": r.get::<_, i64>(2)?, "asked": r.get::<_, String>(3)?}))
        })?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    /// The last requests of a conversation, as the card showed them.
    pub fn turns(&self, chat: i64, most: usize) -> Result<Vec<Value>> {
        let mut read =
            self.db.prepare("SELECT turn, asked, answer FROM tasks WHERE chat = ?1 ORDER BY id DESC LIMIT ?2")?;
        let rows = read.query_map(params![chat, most as i64], |r| {
            let turn: Option<String> = r.get(0)?;
            let (asked, said): (String, String) = (r.get(1)?, r.get(2)?);
            // One that was cut off never got as far as saving its turn.
            let turn = turn.and_then(|t| serde_json::from_str(&t).ok());
            Ok(turn.unwrap_or_else(|| json!({"asked": asked, "steps": [], "said": said, "note": ""})))
        })?;
        let mut turns: Vec<Value> = rows.collect::<rusqlite::Result<_>>()?;
        turns.reverse();
        Ok(turns)
    }

    pub fn action(&self, task: i64, what: &str, level: &str, answer: &str, result: &str) -> Result<()> {
        self.db.execute(
            "INSERT INTO actions VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
            params![task, now(), what, level, answer, result],
        )?;
        Ok(())
    }

    pub fn end(&self, task: i64, how: &str, answer: &str, turn: Option<Value>) -> Result<()> {
        self.db.execute(
            "UPDATE tasks SET ended = ?2, answer = ?3, turn = ?4 WHERE id = ?1",
            params![task, how, answer, turn.map(|t| t.to_string())],
        )?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn memory() -> (tempfile::TempDir, Memory) {
        let dir = tempfile::tempdir().unwrap();
        let memory = Memory::open(dir.path()).unwrap();
        (dir, memory)
    }

    #[test]
    fn a_fact_is_replaced_but_never_changed() {
        let (_dir, mut m) = memory();
        let first = m.remember("preference", "Likes the Tokyo Night theme", "claude", 1, "asked", None).unwrap();
        let second = m.remember("preference", "Likes the Gruvbox theme", "codex", 2, "asked", Some(first)).unwrap();
        assert_eq!(m.current().unwrap().iter().map(|f| f.id).collect::<Vec<_>>(), [second]);
        assert_eq!(m.recall("which themes do I like?", 5).unwrap()[0].id, second);
        assert!(m.recall("what is the weather", 5).unwrap().is_empty());
        assert!(m.remember("fact", "x", "claude", 1, "", Some(first)).is_err());
        assert_eq!(m.remember("fact", "likes the gruvbox THEME", "claude", 1, "", None).unwrap(), second);
        for bad in [
            "UPDATE memories SET text = 'x'",
            "UPDATE memories SET replaces = NULL",
            "DELETE FROM memories",
            "DELETE FROM log",
            "UPDATE log SET what = 'x'",
        ] {
            assert!(m.db.execute(bad, []).is_err(), "{bad}");
        }
        assert!(m.remember("wish", "x", "claude", 1, "", None).is_err());
    }

    #[test]
    fn forgetting_leaves_the_text_nowhere() {
        let (dir, mut m) = memory();
        let first = m.remember("fact", "Zanzibar one", "claude", 1, "Zanzibar why", None).unwrap();
        let second = m.remember("fact", "Zanzibar two", "claude", 1, "", Some(first)).unwrap();
        let kept = m.remember("fact", "Something else", "claude", 1, "", None).unwrap();
        let copy = m.copies().pop().unwrap();
        fs::remove_file(&copy).unwrap();
        m.back_up().unwrap();
        m.forget_many(&[second]).unwrap();
        assert_eq!(m.current().unwrap().iter().map(|f| f.id).collect::<Vec<_>>(), [kept]);
        drop(m);
        for file in [dir.path().join("memory.db"), copy] {
            let bytes = fs::read(&file).unwrap();
            assert!(!bytes.windows(8).any(|w| w == b"Zanzibar"), "{}", file.display());
            assert!(bytes.windows(9).any(|w| w == b"Something"));
        }
        assert!(Memory::open(dir.path()).unwrap().forget_many(&[second]).is_err());
    }

    #[test]
    fn a_conversation_comes_back_whole_and_leaves_whole() {
        let dir = tempfile::tempdir().unwrap();
        let history = History::open(dir.path(), 90).unwrap();
        let first = history.start("claude", "one", None).unwrap();
        history.end(first, "done", "1", Some(json!({"asked": "one", "steps": [], "said": "1", "note": "n"}))).unwrap();
        let other = history.start("claude", "else", None).unwrap();
        let second = history.start("codex", "two", Some(first)).unwrap();
        let chats = history.chats().unwrap();
        assert_eq!(chats.iter().map(|c| c["id"].as_i64().unwrap()).collect::<Vec<_>>(), [other, first]);
        assert_eq!(chats[1]["asked"], "one\ntwo");
        let turns = history.turns(first, 40).unwrap();
        assert_eq!((&turns[0]["note"], &turns[1]["asked"]), (&json!("n"), &json!("two")));
        // Its start is old and its end is not, so all of it stays.
        history.db.execute("UPDATE tasks SET made = 0 WHERE id <> ?1", [second]).unwrap();
        let left = History::open(dir.path(), 90).unwrap().chats().unwrap();
        assert_eq!((left.len(), &left[0]["turns"]), (1, &json!(2)));
    }

    #[test]
    fn an_older_fact_can_go_while_the_newer_stays() {
        let (_dir, mut m) = memory();
        let first = m.remember("fact", "one", "claude", 1, "", None).unwrap();
        let second = m.remember("fact", "two", "claude", 1, "", Some(first)).unwrap();
        m.forget_many(&[first]).unwrap();
        assert_eq!(m.current().unwrap()[0].id, second);
    }

    #[test]
    fn forget_many_clear_and_export_follow_the_rules() {
        let (dir, mut m) = memory();
        let first = m.remember("fact", "Alpha one", "claude", 1, "", None).unwrap();
        let second = m.remember("fact", "Alpha two", "claude", 1, "", Some(first)).unwrap();
        let third = m.remember("preference", "Beta three", "codex", 2, "", None).unwrap();
        // Unknown id fails before deleting valid ones.
        assert!(m.forget_many(&[second, 999]).is_err());
        assert_eq!(m.current().unwrap().len(), 2);
        // Deleting a replacement chain in either order succeeds.
        m.forget_many(&[second, first]).unwrap();
        assert_eq!(m.current().unwrap().iter().map(|f| f.id).collect::<Vec<_>>(), [third]);

        let out = dir.path().join("export.md");
        assert_eq!(m.export_markdown(&out).unwrap(), 1);
        let text = fs::read_to_string(&out).unwrap();
        assert!(text.contains("Beta three") && text.contains("codex") && text.contains("preference"));
        // Refuses to overwrite existing file.
        fs::write(&out, "keep").unwrap();
        assert!(m.export_markdown(&out).is_err());
        assert_eq!(fs::read_to_string(&out).unwrap(), "keep");

        assert_eq!(m.clear().unwrap(), 1);
        assert!(m.current().unwrap().is_empty());
        drop(m);
        let bytes = fs::read(dir.path().join("memory.db")).unwrap();
        assert!(!bytes.windows(4).any(|w| w == b"Beta"));
    }

    #[test]
    fn zero_history_days_keeps_everything() {
        let dir = tempfile::tempdir().unwrap();
        let history = History::open(dir.path(), 0).unwrap();
        let id = history.start("claude", "old", None).unwrap();
        history.db.execute("UPDATE tasks SET made = 0 WHERE id = ?1", [id]).unwrap();
        assert_eq!(History::open(dir.path(), 0).unwrap().chats().unwrap().len(), 1);
        history.clear().unwrap();
        assert!(history.chats().unwrap().is_empty());
    }

    #[test]
    fn secrets_are_refused() {
        for text in [
            "My password is hunter2",
            "card 4111 1111 1111 1111",
            "ghp_abcdefghijklmnop1234",
            "key aB3dE5gH7jK9mN1pQ3sT5v",
            "-----BEGIN OPENSSH",
        ] {
            assert!(secret(text), "{text}");
        }
        for text in [
            "Likes dark themes",
            "Sister is called Maya, born 1998-04-12",
            "Keeps photos in /home/a/Pictures/Holiday2024Trip",
            "Works from 9 to 17",
        ] {
            assert!(!secret(text), "{text}");
        }
    }
}
