//! Changes an agent makes with its own file tool, in the one request the user
//! opened it for. Each still passes the rules, shows on the card and is kept
//! for undoing, like Jill's own.

use crate::hub::{Ask, Hub, Step};
use crate::rules::{self, Level};
use crate::tools;
use serde_json::Value;
use std::path::PathBuf;

/// What an agent is told of anything it tries by itself.
pub const ONLY_JILL: &str = "Only the tools from \"jill\" can do that.";

struct Edit<'a> {
    id: String,
    steps: Vec<Step<'a>>,
    kept: Vec<(PathBuf, Option<Value>)>,
}

pub struct Edits<'a> {
    hub: &'a Hub,
    under_way: Vec<Edit<'a>>,
}

impl<'a> Edits<'a> {
    pub fn new(hub: &'a Hub) -> Self {
        Self { hub, under_way: vec![] }
    }

    /// Whether the agent may make this change now, or what to tell it instead.
    pub fn allow(&mut self, id: &str, paths: &[String], shows: &str) -> Result<(), String> {
        if !self.hub.own_open() {
            return Err(ONLY_JILL.into());
        }
        if paths.is_empty() {
            return Err("It did not say which file it would change, so it was not allowed.".into());
        }
        let real: Vec<PathBuf> = paths
            .iter()
            .map(|p| rules::real_path(p, &self.hub.home).ok_or("That path can't be used."))
            .collect::<Result<_, _>>()?;
        if self.under_way.iter().any(|e| e.id == id && e.kept.iter().map(|k| &k.0).eq(real.iter())) {
            // Asked about twice, as OpenCode does for files outside its folder.
            return Ok(());
        }
        let mut edit = Edit { id: id.to_owned(), steps: vec![], kept: vec![] };
        let allowed = real.into_iter().try_for_each(|path| {
            let what = tools::shown(format!("{}\n{shows}", path.display()).trim_end());
            let step = match rules::change(&path) {
                Level::Major => self.hub.permit_open(&what),
                level => self.hub.permit(Ask { level, title: "Change this file?", why: "", what: &what, note: "" }),
            };
            edit.steps.push(step.map_err(|e| format!("{e:#}"))?);
            let kept = self.hub.with_undo(|undo| undo.keep(&path)).map_err(|e| format!("{e:#}"))?;
            edit.kept.push((path, kept));
            Ok(())
        });
        if allowed.is_ok() {
            self.under_way.push(edit);
        } else {
            for step in edit.steps {
                let _ = step.failed(anyhow::anyhow!("did not run"));
            }
        }
        allowed
    }

    pub fn ended(&mut self, id: &str, worked: bool) {
        while let Some(at) = self.under_way.iter().position(|e| e.id == id) {
            let edit = self.under_way.remove(at);
            for (path, kept) in edit.kept {
                let _ = self.hub.with_undo(|undo| match kept {
                    Some(kept) => undo.changed(&path, kept),
                    None => undo.beyond(&format!("{} was too large to keep a copy of", path.display())),
                });
            }
            for step in edit.steps {
                let _ = if worked {
                    step.done("Changed with the agent's own tool.".into())
                } else {
                    step.failed(anyhow::anyhow!("It didn't work"))
                };
            }
        }
    }
}

impl Drop for Edits<'_> {
    /// Whatever the agent did not say more about may still have happened.
    fn drop(&mut self) {
        while let Some(id) = self.under_way.first().map(|e| e.id.clone()) {
            self.ended(&id, true);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn its_own_edits_are_shut_until_opened_and_can_be_undone() {
        let home = std::env::temp_dir().join(format!("jill-own-{}", std::process::id()));
        std::fs::create_dir_all(home.join("data/agent")).unwrap();
        let home = home.canonicalize().unwrap();
        let (requests, _kept) = std::sync::mpsc::channel();
        let hub = Hub::new(home.clone(), home.join("data"), requests).unwrap();
        hub.begin("write it", "opencode", false).unwrap();
        let file = home.join("note.txt");
        std::fs::write(&file, "before").unwrap();
        let paths = [file.display().to_string()];
        {
            let mut edits = Edits::new(&hub);
            assert!(edits.allow("1", &paths, "").is_err());
            hub.open_own();
            // Asked about twice, and done once.
            assert!(edits.allow("1", &paths, "").is_ok());
            assert!(edits.allow("1", &paths, "").is_ok());
            assert!(edits.allow("2", &[home.join(".config/anarchy/jill.json").display().to_string()], "").is_err());
            std::fs::write(&file, "after").unwrap();
            edits.ended("1", true);
        }
        hub.end(Ok("done".into()));
        assert_eq!(hub.undo().unwrap(), "It's all as it was before.");
        assert_eq!(std::fs::read_to_string(&file).unwrap(), "before");
        hub.begin("and again", "opencode", false).unwrap();
        assert!(!hub.own_open());
        let _ = std::fs::remove_dir_all(home);
    }
}
