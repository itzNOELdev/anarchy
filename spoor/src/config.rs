use crate::format::{
    about, file_mtime_pair, file_mtime_secs, first_line, glob_paths, is_name, put, read_session,
    restore_mtime, windows_of, write_session, SessionLine,
};
use crate::safety::{DARING, IN_TERMINAL};
use rustix::process::getuid;
use serde_json::Value;
use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};

pub const CHOICES: &[&str] = &["always", "ask", "offer", "never"];
pub const SAVINGS: &[&str] = &["automatic", "manual", "off"];
pub const HOWS: &[&str] = &["open", "quiet", "never"];
pub const TOO_SOON_S: f64 = 120.0;

#[derive(Debug, Clone)]
pub struct Paths {
    pub home: String,
    pub config: PathBuf,
    pub runtime: PathBuf,
    pub dir: PathBuf,
    pub saved: PathBuf,
    pub plan: PathBuf,
    pub choice: PathBuf,
    pub inside: PathBuf,
    pub picked: PathBuf,
    pub fresh: PathBuf,
    pub rules: PathBuf,
    pub saving: PathBuf,
    pub replay: PathBuf,
    pub in_use: PathBuf,
    pub reopened: PathBuf,
    pub dared: PathBuf,
    pub extras: PathBuf,
    pub own_extras: PathBuf,
    pub closing_s: f64,
}

impl Paths {
    pub fn from_env() -> Self {
        let home = std::env::var("HOME").unwrap_or_else(|_| "/".to_string());
        let config = PathBuf::from(
            std::env::var("XDG_CONFIG_HOME")
                .ok()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| format!("{home}/.config")),
        );
        let state = PathBuf::from(
            std::env::var("XDG_STATE_HOME")
                .ok()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| format!("{home}/.local/state")),
        );
        let runtime = PathBuf::from(
            std::env::var("XDG_RUNTIME_DIR")
                .ok()
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| format!("/run/user/{}", getuid().as_raw())),
        );
        let dir = state.join("reynard/sessions");
        let saved = dir.join("saved");
        let choice = config.join("reynard/defaults/session");
        let reynard_path = std::env::var("REYNARD_PATH").unwrap_or_default();
        let closing_s = std::env::var("REYNARD_SESSION_CLOSING_S")
            .ok()
            .and_then(|s| s.parse::<f64>().ok())
            .filter(|v| *v > 0.0)
            .unwrap_or(60.0);

        Self {
            home,
            plan: runtime.join("reynard-session-plan"),
            picked: PathBuf::from(format!("{}-name", choice.display())),
            fresh: PathBuf::from(format!("{}-fresh", choice.display())),
            saving: PathBuf::from(format!("{}-saving", choice.display())),
            replay: PathBuf::from(format!("{}-commands", choice.display())),
            rules: config.join("reynard/session-apps"),
            inside: dir.join("inside"),
            in_use: runtime.join("reynard-session-in-use"),
            reopened: runtime.join("reynard-session-reopened"),
            dared: dir.join("dared"),
            extras: PathBuf::from(format!("{reynard_path}/default/reynard/session-extras.json")),
            own_extras: config.join("reynard/session-extras.json"),
            choice,
            dir,
            saved,
            config,
            runtime,
            closing_s,
        }
    }

    pub fn data_dirs(&self) -> Vec<PathBuf> {
        let mut dirs = Vec::new();
        let data_home = std::env::var("XDG_DATA_HOME")
            .ok()
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| format!("{}/.local/share", self.home));
        dirs.push(data_home);
        let xdg_data_dirs = std::env::var("XDG_DATA_DIRS")
            .ok()
            .filter(|s| !s.is_empty())
            .unwrap_or_else(|| "/usr/local/share:/usr/share".to_string());
        for d in xdg_data_dirs.split(':') {
            if !d.is_empty() {
                dirs.push(d.to_string());
            }
        }
        dirs.push(format!("{}/.local/share/flatpak/exports/share", self.home));
        dirs.push("/var/lib/flatpak/exports/share".to_string());
        let mut uniq = Vec::new();
        for d in dirs {
            let p = PathBuf::from(d);
            if !uniq.contains(&p) {
                uniq.push(p);
            }
        }
        uniq
    }

    pub fn is_ours(&self, path: &Path) -> bool {
        if path == self.reopened {
            return true;
        }
        let Ok(real) = fs::canonicalize(path) else {
            return false;
        };
        let Ok(dir_real) = fs::canonicalize(&self.dir) else {
            return false;
        };
        real.starts_with(dir_real)
    }

    pub fn session_path(&self, name: &str) -> Result<PathBuf, String> {
        if !is_name(name) {
            return Err(format!("no session can be called {name:?}"));
        }
        Ok(self.saved.join(name))
    }

    pub fn saved_name(&self, path: &Path) -> String {
        if path.parent() == Some(self.saved.as_path()) {
            path.file_name()
                .map(|n| n.to_string_lossy().to_string())
                .unwrap_or_default()
        } else {
            String::new()
        }
    }

    pub fn level(&self) -> &'static str {
        if !self.replay.is_file() {
            return "off";
        }
        if first_line(&self.replay).trim() == DARING {
            DARING
        } else {
            "on"
        }
    }

    pub fn replays(&self) -> bool {
        self.level() != "off"
    }

    pub fn login_choice(&self) -> String {
        let c = first_line(&self.choice).trim().to_string();
        if CHOICES.contains(&c.as_str()) {
            c
        } else {
            "always".to_string()
        }
    }

    pub fn saving(&self) -> String {
        let s = first_line(&self.saving).trim().to_string();
        if SAVINGS.contains(&s.as_str()) {
            s
        } else {
            "automatic".to_string()
        }
    }

    pub fn read_rules(&self) -> BTreeMap<String, String> {
        let mut rules = BTreeMap::new();
        if let Ok(text) = fs::read_to_string(&self.rules) {
            for line in text.lines() {
                if let Some((how, app)) = line.trim().split_once(' ')
                    && HOWS.contains(&how)
                    && !app.is_empty()
                {
                    rules.insert(app.to_string(), how.to_string());
                }
            }
        }
        rules
    }

    pub fn picked(&self) -> String {
        let name = first_line(&self.picked);
        if is_name(&name) && !windows_of(&read_session(&self.saved.join(&name))).is_empty() {
            name
        } else {
            String::new()
        }
    }

    pub fn newest_saved(&self) -> Option<PathBuf> {
        let pattern = format!("{}/*", self.saved.display());
        glob_paths(&pattern)
            .into_iter()
            .filter(|p| !p.to_string_lossy().ends_with(".new"))
            .max_by(|a, b| file_mtime_secs(a).total_cmp(&file_mtime_secs(b)))
    }

    pub fn renew_last(&self) {
        let mode = self.saving();
        if mode == "automatic" {
            return;
        }
        let newest = if mode == "manual" {
            self.newest_saved()
        } else {
            None
        };
        let last = self.dir.join("last");
        if let Some(src) = newest {
            let tmp = self.dir.join("last.new");
            let _ = fs::create_dir_all(&self.dir);
            if fs::copy(&src, &tmp).is_ok() {
                if let Some(mt) = file_mtime_pair(&src) {
                    restore_mtime(&tmp, mt);
                }
                let _ = fs::rename(&tmp, &last);
            }
        } else if last.exists() {
            let _ = fs::remove_file(&last);
        }
    }

    pub fn at_login_path(&self) -> PathBuf {
        let p = self.picked();
        if !p.is_empty() {
            self.saved.join(p)
        } else {
            self.dir.join("last")
        }
    }

    pub fn watch_for_loops(&self) -> bool {
        let mut too_soon = false;
        if self.level() == DARING && self.dared.is_file() {
            let last = self.dir.join("last");
            let ended = if last.is_file() {
                file_mtime_secs(&last)
            } else {
                0.0
            };
            too_soon = ended - file_mtime_secs(&self.dared) < TOO_SOON_S;
        }
        if self.level() == DARING && !too_soon {
            let _ = put(&self.dared, "");
        } else if self.dared.is_file() {
            let _ = fs::remove_file(&self.dared);
        }
        too_soon
    }

    pub fn forget_commands(&self, keys: &[&str]) {
        let mut targets = glob_paths(&format!("{}/[1-3]", self.dir.display()));
        targets.push(self.dir.join("now"));
        targets.push(self.dir.join("last"));
        targets.push(self.inside.clone());
        targets.extend(glob_paths(&format!("{}/*", self.saved.display())));

        for path in targets {
            let mut lines = read_session(&path);
            let mut kept = false;
            for (kind, fields) in &mut lines {
                if kind != "window" {
                    continue;
                }
                for key in keys {
                    if fields.remove(*key).is_some() {
                        kept = true;
                    }
                }
                let has_key = fields
                    .get("tabs")
                    .map(|t| keys.iter().any(|k| t.contains(&format!("\"{k}\""))))
                    .unwrap_or(false);
                if has_key && let Some(tabs_raw) = fields.get_mut("tabs") {
                    match serde_json::from_str::<Value>(tabs_raw) {
                        Ok(Value::Array(mut tabs)) => {
                            for tab in &mut tabs {
                                if let Some(Value::Array(panes)) = tab.get_mut("panes") {
                                    for pane in panes {
                                        if let Some(obj) = pane.as_object_mut() {
                                            for key in keys {
                                                obj.remove(*key);
                                            }
                                        }
                                    }
                                }
                            }
                            *tabs_raw = serde_json::to_string(&tabs).unwrap_or_default();
                        }
                        _ => {
                            tabs_raw.clear();
                        }
                    }
                    kept = true;
                }
            }
            if kept {
                let mt = file_mtime_pair(&path);
                write_session(&path, &lines, true).unwrap_or_else(|e| {
                    crate::fail(&format!("cannot erase commands from {}: {e}", path.display()))
                });
                if let Some(times) = mt {
                    restore_mtime(&path, times);
                }
            }
        }
    }

    pub fn in_use_get(&self) -> String {
        let sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").unwrap_or_default();
        let line = first_line(&self.in_use);
        if let Some((was, kept)) = line.split_once('\t')
            && was == sig
            && is_name(kept)
            && self.saved.join(kept).is_file()
        {
            return kept.to_string();
        }
        String::new()
    }

    pub fn in_use_set(&self, name: &str) {
        let sig = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").unwrap_or_default();
        let _ = put(&self.in_use, &format!("{sig}\t{name}\n"));
    }

    pub fn keep_up(&self, lines: &[SessionLine], rules: &BTreeMap<String, String>, app_id_of: impl Fn(&BTreeMap<String, String>) -> String) {
        let name = self.in_use_get();
        if name.is_empty() {
            return;
        }
        let target = self.saved.join(&name);
        let was = read_session(&target);
        if !about(&was).and_then(|f| f.get("follows")).is_some_and(|v| !v.is_empty()) {
            return;
        }
        let filtered = without_private(lines, rules, app_id_of);
        if windows_of(&filtered).is_empty() {
            return;
        }
        let updated: Vec<SessionLine> = filtered
            .into_iter()
            .map(|(k, mut f)| {
                if k == "session" {
                    f.insert("kept".to_string(), "1".to_string());
                    f.insert("follows".to_string(), "1".to_string());
                }
                (k, f)
            })
            .collect();
        if updated != was {
            let _ = write_session(&target, &updated, true);
            self.renew_last();
        }
    }
}

pub fn without_private(
    lines: &[SessionLine],
    rules: &BTreeMap<String, String>,
    app_id_of: impl Fn(&BTreeMap<String, String>) -> String,
) -> Vec<SessionLine> {
    lines
        .iter()
        .filter(|(kind, fields)| kind != "window" || rules.get(&app_id_of(fields)).map(String::as_str) != Some("never"))
        .cloned()
        .collect()
}

#[derive(Debug, Clone, Default)]
pub struct Extras {
    pub programs: BTreeMap<String, serde_json::Map<String, Value>>,
    pub chromium: BTreeMap<String, String>,
    pub firefox: BTreeMap<String, String>,
    pub editors: BTreeMap<String, bool>,
    pub agents: BTreeMap<String, serde_json::Map<String, Value>>,
    pub once: BTreeMap<String, bool>,
}

impl Extras {
    pub fn load(paths: &Paths) -> Self {
        let mut extras = Self::default();
        for path in [&paths.extras, &paths.own_extras] {
            let raw = match fs::read_to_string(path) {
                Ok(s) => s,
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
                Err(e) => {
                    eprintln!("reynard-session: {}: {e}", path.display());
                    continue;
                }
            };
            let val: Value = match serde_json::from_str(&raw) {
                Ok(v) => v,
                Err(e) => {
                    eprintln!("reynard-session: {}: {e}", path.display());
                    continue;
                }
            };
            let Some(obj) = val.as_object() else {
                eprintln!("reynard-session: {}: expected JSON object", path.display());
                continue;
            };
            if let Some(m) = obj.get("programs").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(inner) = v.as_object() {
                        extras.programs.insert(k.clone(), inner.clone());
                    }
                }
            }
            if let Some(m) = obj.get("chromium").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(s) = v.as_str() {
                        extras.chromium.insert(k.clone(), s.to_string());
                    }
                }
            }
            if let Some(m) = obj.get("firefox").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(s) = v.as_str() {
                        extras.firefox.insert(k.clone(), s.to_string());
                    }
                }
            }
            if let Some(m) = obj.get("editors").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(b) = v.as_bool() {
                        extras.editors.insert(k.clone(), b);
                    }
                }
            }
            if let Some(m) = obj.get("agents").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(inner) = v.as_object() {
                        extras.agents.insert(k.clone(), inner.clone());
                    }
                }
            }
            if let Some(m) = obj.get("once").and_then(Value::as_object) {
                for (k, v) in m {
                    if let Some(b) = v.as_bool() {
                        extras.once.insert(k.clone(), b);
                    }
                }
            }
        }
        extras
    }

    pub fn words_in(value: Option<&Value>) -> Vec<String> {
        let Some(Value::Array(arr)) = value else {
            return Vec::new();
        };
        let mut out = Vec::with_capacity(arr.len());
        for item in arr {
            match item.as_str() {
                Some(s) if !s.is_empty() => out.push(s.to_string()),
                _ => return Vec::new(),
            }
        }
        out
    }

    pub fn program_rule(&self, paths: &Paths, rules: &BTreeMap<String, String>, name: &str) -> String {
        let known = self.programs.contains_key(name)
            || paths.level() == DARING
            || (paths.replays() && !crate::safety::is_once(self, name));
        rules
            .get(&format!("{IN_TERMINAL}{name}"))
            .cloned()
            .unwrap_or_else(|| if known { "open".to_string() } else { "never".to_string() })
    }

    pub fn is_private(&self, rules: &BTreeMap<String, String>, name: &str) -> bool {
        !name.is_empty() && rules.get(&format!("{IN_TERMINAL}{name}")).map(String::as_str) == Some("never")
    }
}
