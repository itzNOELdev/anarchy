use crate::config::{Extras, Paths};
use crate::format::{
    basename, glob_paths, is_executable_file, read_plain, safe_change, shlex_join, shlex_quote,
    shlex_split, unescape_systemd_unit, url_hostname, which,
};
use crate::proc_info::{proc_read, proc_started_after};
use crate::safety::{
    is_valid_chat, may_dare, may_repeat, name_in, words_of, DARING, IN_TERMINAL, MARK, RUNNERS_RE,
    WEB_APP_RE,
};
use regex::Regex;
use rustix::fs::{Mode, OFlags, openat, CWD};
use rustix::process::getuid;
use serde_json::Value;
use std::collections::{BTreeMap, HashSet};
use std::fs::{self, File};
use std::io::Write;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::sync::LazyLock;

static FMT_TOKEN_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^%[a-zA-Z]$").unwrap());
static TAKES_FILES_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"%[fFuU]").unwrap());
static FLATPAK_SCOPE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^app-flatpak-(.+)-\d+\.scope$").unwrap());
static STARTED_SCOPE_RE: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"^app-(?:Hyprland-)?(.+)-[0-9a-f]+\.scope$").unwrap());
static LOWER_ALPHA_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^[a-z]+$").unwrap());
static EXIT_TYPE_RE: LazyLock<regex::bytes::Regex> =
    LazyLock::new(|| regex::bytes::Regex::new(r#"("exit_type"\s*:\s*")(?:Crashed|SessionEnded)(")"#).unwrap());
static PREFS_END_RE: LazyLock<regex::bytes::Regex> =
    LazyLock::new(|| regex::bytes::Regex::new(r#"\nuser_pref\(".*\);\n$"#).unwrap());

#[derive(Debug, Clone)]
pub struct Entry {
    pub id: String,
    pub keys: BTreeMap<String, String>,
    pub new_window: String,
}

impl Entry {
    pub fn from_file(app_id: String, path: &Path) -> std::io::Result<Self> {
        let text = String::from_utf8_lossy(&fs::read(path)?).into_owned();
        let mut keys = BTreeMap::new();
        let mut new_window = String::new();
        let mut section = String::new();
        for raw_line in text.lines() {
            let line = raw_line.trim();
            if line.starts_with('[') {
                section = line.to_string();
            } else if !line.starts_with('#')
                && let Some((k, v)) = line.split_once('=')
            {
                let ks = k.trim();
                let vs = v.trim();
                if section == "[Desktop Entry]" {
                    keys.entry(ks.to_string()).or_insert_with(|| vs.to_string());
                } else if section.eq_ignore_ascii_case("[desktop action new-window]") && ks == "Exec"
                {
                    new_window = vs.to_string();
                }
            }
        }
        Ok(Self {
            id: app_id,
            keys,
            new_window,
        })
    }

    pub fn words(&self, line: &str, files: &[String]) -> Vec<String> {
        let Some(words) = shlex_split(&line.replace("\\\\", "\\")) else {
            return Vec::new();
        };
        let mut out = Vec::new();
        for w in words {
            match w.as_str() {
                "%f" | "%u" => {
                    if let Some(first) = files.first() {
                        out.push(first.clone());
                    }
                }
                "%F" | "%U" => {
                    out.extend(files.iter().cloned());
                }
                other if !FMT_TOKEN_RE.is_match(other) => {
                    out.push(other.replace("%%", "%"));
                }
                _ => {}
            }
        }
        out
    }

    pub fn command(&self, files: &[String], new_window: bool) -> Vec<String> {
        let line = if new_window {
            self.new_window.as_str()
        } else {
            self.keys.get("Exec").map(String::as_str).unwrap_or("")
        };
        self.words(line, files)
    }

    pub fn option_flag(&self, key: &str) -> &str {
        self.keys
            .get(&format!("X-{key}"))
            .or_else(|| self.keys.get(key))
            .map(String::as_str)
            .unwrap_or("")
    }

    pub fn option_args(&self, key: &str, value: &str) -> Vec<String> {
        let flag = self.option_flag(key);
        if flag.is_empty() {
            Vec::new()
        } else if flag.ends_with('=') {
            vec![format!("{flag}{value}")]
        } else {
            vec![flag.to_string(), value.to_string()]
        }
    }

    pub fn is_terminal(&self) -> bool {
        self.keys
            .get("Categories")
            .map(|c| c.split(';').any(|p| p == "TerminalEmulator"))
            .unwrap_or(false)
    }

    pub fn takes_files(&self) -> bool {
        self.keys
            .get("Exec")
            .map(|e| TAKES_FILES_RE.is_match(e))
            .unwrap_or(false)
    }
}

pub fn load_entries(paths: &Paths) -> BTreeMap<String, Entry> {
    let mut entries = BTreeMap::new();
    for data in paths.data_dirs() {
        let root = data.join("applications");
        let root_str = root.to_string_lossy();
        let pat = format!("{root_str}/**/*.desktop");
        for path in glob_paths(&pat) {
            let Ok(rel) = path.strip_prefix(&root) else {
                continue;
            };
            let rel_s = rel.to_string_lossy();
            let Some(stem) = rel_s.strip_suffix(".desktop") else {
                continue;
            };
            let app_id = stem.replace('/', "-");
            if !entries.contains_key(&app_id)
                && let Ok(entry) = Entry::from_file(app_id.clone(), &path)
            {
                entries.insert(app_id, entry);
            }
        }
    }
    entries
}

pub fn find_entry<'a>(
    window: &BTreeMap<String, String>,
    entries: &'a BTreeMap<String, Entry>,
) -> Option<&'a Entry> {
    let known: BTreeMap<&str, &Entry> = entries
        .iter()
        .filter(|(_, e)| e.keys.get("Hidden").map(String::as_str) != Some("true"))
        .map(|(k, v)| (k.as_str(), v))
        .collect();
    let scope = unescape_systemd_unit(window.get("scope").map(String::as_str).unwrap_or(""));
    let cls = window.get("class").map(String::as_str).unwrap_or("");
    if let Some(caps) = FLATPAK_SCOPE_RE.captures(&scope)
        && let Some(e) = known.get(&caps[1])
    {
        return Some(*e);
    }
    let cls_low = cls.to_ascii_lowercase();
    if !cls_low.is_empty() {
        for (id, e) in known.iter().rev() {
            if id.to_ascii_lowercase() == cls_low {
                return Some(*e);
            }
        }
        for e in known.values() {
            if e.keys
                .get("StartupWMClass")
                .map(|s| s.eq_ignore_ascii_case(cls))
                .unwrap_or(false)
            {
                return Some(*e);
            }
        }
    }
    let program = basename(window.get("exe").map(String::as_str).unwrap_or(""));
    if !program.is_empty() && !RUNNERS_RE.is_match(program) {
        let mut shown: Vec<&&Entry> = known.values().collect();
        shown.sort_by_key(|e| e.keys.get("NoDisplay").map(String::as_str) == Some("true"));
        for e in shown {
            let cmd = e.command(&[], false);
            if cmd.first().map(|s| basename(s) == program).unwrap_or(false) {
                return Some(*e);
            }
        }
    }
    if let Some(caps) = STARTED_SCOPE_RE.captures(&scope)
        && let Some(e) = known.get(&caps[1])
    {
        return Some(*e);
    }
    None
}

pub fn terminal_for<'a>(
    window: &BTreeMap<String, String>,
    entries: &'a BTreeMap<String, Entry>,
) -> Option<&'a Entry> {
    let program = basename(window.get("exe").map(String::as_str).unwrap_or(""));
    let scope = window.get("scope").map(String::as_str).unwrap_or("");
    let mut found: Option<&Entry> = None;
    if !scope.starts_with("app-flatpak-") {
        for entry in entries.values() {
            if !entry.is_terminal()
                || entry.keys.get("NoDisplay").map(String::as_str) == Some("true")
            {
                continue;
            }
            let cmd = entry.command(&[], false);
            if let Some(first) = cmd.first()
                && basename(first).trim_start_matches("launch-") == program
                && !cmd.iter().any(|a| a == "--server")
            {
                let replace = found
                    .map(|f| {
                        f.option_flag("TerminalArgExec").is_empty()
                            && !entry.option_flag("TerminalArgExec").is_empty()
                    })
                    .unwrap_or(true);
                if replace {
                    found = Some(entry);
                }
            }
        }
    }
    if found.is_none()
        && let Some(e) = find_entry(window, entries)
        && e.is_terminal()
    {
        found = Some(e);
    }
    found
}

#[derive(Debug, Clone)]
pub struct App {
    pub window: BTreeMap<String, String>,
    pub cls: String,
    pub url: String,
    pub new_window: bool,
    pub entry: Option<Entry>,
    pub terminal: bool,
    pub id: String,
    pub chromium: String,
    pub firefox: String,
    pub editor: bool,
    pub home: String,
    pub config: PathBuf,
    pub runtime: PathBuf,
    pub level: &'static str,
    pub too_soon: bool,
    pub extras: Extras,
    pub rules: BTreeMap<String, String>,
}

impl App {
    pub fn from_window(
        window: &BTreeMap<String, String>,
        explicit_entry: Option<&Entry>,
        paths: &Paths,
        extras: &Extras,
        rules: &BTreeMap<String, String>,
        entries: &BTreeMap<String, Entry>,
    ) -> Self {
        Self::build(window, explicit_entry, paths, extras, rules, entries, false)
    }

    pub fn build(
        window: &BTreeMap<String, String>,
        explicit_entry: Option<&Entry>,
        paths: &Paths,
        extras: &Extras,
        rules: &BTreeMap<String, String>,
        entries: &BTreeMap<String, Entry>,
        too_soon: bool,
    ) -> Self {
        let cls = window.get("class").cloned().unwrap_or_default();
        let mut url = String::new();
        let web_caps = WEB_APP_RE.captures(&cls);
        let term_entry = if web_caps.is_none() && explicit_entry.is_none() {
            terminal_for(window, entries).cloned()
        } else {
            None
        };
        let terminal = term_entry.is_some();
        let entry = if let Some(caps) = web_caps {
            let name = &caps["name"];
            let (host, path) = match name.split_once("__") {
                Some((h, p)) => (h, p),
                None => (name, ""),
            };
            let found = entries
                .values()
                .find(|e| {
                    let exec = e.keys.get("Exec").map(String::as_str).unwrap_or("");
                    exec.contains(host) && exec.contains("webapp")
                })
                .cloned();
            let known_url = found.as_ref().and_then(|e| {
                e.command(&[], false)
                    .into_iter()
                    .find(|w| url_hostname(w) == host.to_ascii_lowercase())
            });
            let ran = window.get("url").map(String::as_str).unwrap_or("");
            url = if !ran.is_empty() && url_hostname(ran) == host.to_ascii_lowercase() {
                ran.to_string()
            } else {
                known_url.unwrap_or_else(|| format!("https://{host}/{}", path.replace('_', "/")))
            };
            found
        } else if terminal {
            term_entry
        } else {
            explicit_entry
                .cloned()
                .or_else(|| find_entry(window, entries).cloned())
        };

        let mut names = Vec::new();
        let exe_base = basename(window.get("exe").map(String::as_str).unwrap_or(""));
        if !exe_base.is_empty() {
            names.push(exe_base.to_string());
        }
        if let Some(ref e) = entry
            && !e.id.is_empty()
        {
            names.push(e.id.clone());
        }
        names.sort();
        names.dedup();

        let own_class = cls.starts_with("org.reynard.") || cls.starts_with("TUI.");
        let id = match &entry {
            Some(e) if !(terminal && own_class) => e.id.clone(),
            _ => cls.clone(),
        };
        let plain = url.is_empty() && !terminal;
        let chromium = if plain {
            names
                .iter()
                .find_map(|n| extras.chromium.get(n))
                .cloned()
                .unwrap_or_default()
        } else {
            String::new()
        };
        let firefox = if plain {
            names
                .iter()
                .find_map(|n| extras.firefox.get(n))
                .cloned()
                .unwrap_or_default()
        } else {
            String::new()
        };
        let editor = plain
            && names
                .iter()
                .any(|n| extras.editors.get(n).copied().unwrap_or(false));

        Self {
            window: window.clone(),
            cls,
            url,
            new_window: false,
            entry,
            terminal,
            id,
            chromium,
            firefox,
            editor,
            home: paths.home.clone(),
            config: paths.config.clone(),
            runtime: paths.runtime.clone(),
            level: paths.level(),
            too_soon,
            extras: extras.clone(),
            rules: rules.clone(),
        }
    }

    pub fn browser(&self) -> bool {
        !self.chromium.is_empty() || !self.firefox.is_empty()
    }

    pub fn own_class(&self) -> bool {
        self.cls.starts_with("org.reynard.") || self.cls.starts_with("TUI.")
    }

    pub fn named(&self) -> bool {
        if !self.terminal {
            return false;
        }
        let Some(ref e) = self.entry else {
            return false;
        };
        let cls_low = self.cls.to_ascii_lowercase();
        let exe_base = basename(self.window.get("exe").map(String::as_str).unwrap_or(""));
        let swm = e.keys.get("StartupWMClass").map(String::as_str).unwrap_or("");
        !e.id.eq_ignore_ascii_case(&cls_low)
            && !swm.eq_ignore_ascii_case(&cls_low)
            && !exe_base.eq_ignore_ascii_case(&cls_low)
    }

    pub fn once(&self) -> bool {
        self.browser() || self.editor
    }

    pub fn program_rule(&self, name: &str) -> String {
        let known = self.extras.programs.contains_key(name)
            || self.level == DARING
            || (self.level != "off" && !crate::safety::is_once(&self.extras, name));
        self.rules
            .get(&format!("{IN_TERMINAL}{name}"))
            .cloned()
            .unwrap_or_else(|| if known { "open".to_string() } else { "never".to_string() })
    }

    pub fn program(&self) -> String {
        let name = self
            .window
            .get("program")
            .and_then(|s| s.split('\0').next())
            .unwrap_or("");
        if !name.is_empty() && self.program_rule(name) != "never" {
            name.to_string()
        } else {
            String::new()
        }
    }

    pub fn is_started_by(&self, argv: &[String]) -> bool {
        let entry_cmd = self
            .entry
            .as_ref()
            .map(|e| e.command(&[], false))
            .unwrap_or_default();
        let script = if argv
            .first()
            .map(|a| RUNNERS_RE.is_match(basename(a)))
            .unwrap_or(false)
        {
            1
        } else {
            0
        };
        if entry_cmd.is_empty() || argv.len() <= script {
            return !argv.is_empty() && self.entry.is_none();
        }
        let Some(known) = which(&entry_cmd[0]) else {
            return false;
        };
        let Ok(known_real) = fs::canonicalize(known) else {
            return false;
        };
        argv.iter().take(script + 1).any(|arg| {
            let p = which(arg).unwrap_or_else(|| PathBuf::from(arg));
            fs::canonicalize(p).map(|r| r == known_real).unwrap_or(false)
        })
    }

    pub fn again(&self) -> Vec<String> {
        if self.level == "off" || self.once() {
            return Vec::new();
        }
        let mut words: Vec<String> = self
            .window
            .get("command")
            .map(|s| s.split('\0').map(str::to_string).collect())
            .unwrap_or_default();
        if !may_repeat(&self.extras, &words) {
            words = self
                .window
                .get("dared")
                .map(|s| s.split('\0').map(str::to_string).collect())
                .unwrap_or_default();
            if self.level != DARING || self.too_soon || !may_dare(&words) {
                return Vec::new();
            }
        }
        let blocked = if self.terminal {
            let names: HashSet<String> = if words.first().map(String::as_str) == Some("bash")
                && words.get(1).map(String::as_str) == Some("-c")
            {
                words_of(&words)
            } else {
                let n = name_in(&words);
                let chosen = if !n.is_empty() {
                    n
                } else {
                    basename(&words[0]).to_string()
                };
                [chosen].into_iter().collect()
            };
            let single = names.len() == 1;
            names.iter().any(|n| {
                let r = if single {
                    self.program_rule(n)
                } else {
                    self.rules
                        .get(&format!("{IN_TERMINAL}{n}"))
                        .cloned()
                        .unwrap_or_default()
                };
                r == "never"
            })
        } else {
            self.rules.get(&self.id).map(String::as_str) == Some("never")
        };
        if blocked {
            return Vec::new();
        }
        let target = if Path::new(&words[0]).is_absolute() || !words[0].contains('/') {
            words[0].clone()
        } else {
            Path::new(&self.folder())
                .join(&words[0])
                .to_string_lossy()
                .into_owned()
        };
        if which(&target).is_some() {
            words
        } else {
            Vec::new()
        }
    }

    pub fn loose(&self) -> String {
        if self.entry.is_some() || !self.url.is_empty() {
            return String::new();
        }
        let exe = self.window.get("exe").map(String::as_str).unwrap_or("");
        let runs = exe.starts_with('/')
            && !RUNNERS_RE.is_match(basename(exe))
            && !exe.contains("/.mount_");
        if runs && is_executable_file(Path::new(exe)) {
            exe.to_string()
        } else {
            String::new()
        }
    }

    pub fn reopens(&self) -> bool {
        if !self.url.is_empty() {
            return true;
        }
        if !self.loose().is_empty() {
            let def = if self.level != "off" { "open" } else { "never" };
            let r = self.rules.get(&self.id).map(String::as_str).unwrap_or(def);
            return matches!(r, "open" | "quiet");
        }
        if self.terminal && self.own_class() {
            return self.window.get("agent").is_some_and(|s| !s.is_empty())
                || !self.program().is_empty()
                || !self.again().is_empty();
        }
        if self.entry.is_none() && !self.again().is_empty() {
            return true;
        }
        self.entry
            .as_ref()
            .map(|e| !e.command(&[], false).is_empty())
            .unwrap_or(false)
    }

    pub fn name(&self, entries: &BTreeMap<String, Entry>) -> String {
        if self.terminal && self.own_class() {
            let prog = self
                .window
                .get("agent")
                .filter(|s| !s.is_empty())
                .map(String::as_str)
                .or_else(|| self.window.get("program").and_then(|s| s.split('\0').next()))
                .unwrap_or("");
            if !prog.is_empty() {
                if let Some(e) = entries.get(prog) {
                    return e
                        .keys
                        .get("Name")
                        .cloned()
                        .unwrap_or_else(|| prog.to_string());
                }
                return prog.to_string();
            }
            return self
                .cls
                .rsplit_once('.')
                .map(|(_, s)| s)
                .unwrap_or(&self.cls)
                .to_string();
        }
        if let Some(ref e) = self.entry {
            return e
                .keys
                .get("Name")
                .cloned()
                .unwrap_or_else(|| self.id.clone());
        }
        let loose = self.loose();
        if !loose.is_empty() {
            basename(&loose).to_string()
        } else {
            self.cls.clone()
        }
    }

    pub fn icon(&self) -> String {
        self.entry
            .as_ref()
            .and_then(|e| e.keys.get("Icon").cloned())
            .unwrap_or_default()
    }

    pub fn folder(&self) -> String {
        let mut f = self.window.get("folder").cloned().unwrap_or_default();
        if f.is_empty() {
            let at = self.window.get("at").map(String::as_str).unwrap_or("");
            f = crate::format::expanduser(at, &self.home);
        }
        if !f.is_empty() && Path::new(&f).is_dir() {
            f
        } else {
            self.home.clone()
        }
    }

    pub fn inside(&self) -> Vec<String> {
        let agent = self.window.get("agent").map(String::as_str).unwrap_or("");
        let name = self.program();
        let again = self.again();
        let mut run: Vec<String> = Vec::new();
        let mut otherwise: Vec<String> = Vec::new();

        if let Some(known) = self.extras.agents.get(agent) {
            let session = self
                .window
                .get("conversation")
                .map(String::as_str)
                .unwrap_or("");
            let mut resume = if is_valid_chat(session) {
                Extras::words_in(known.get("resume"))
            } else {
                Vec::new()
            };
            let home_var = known.get("home").and_then(Value::as_str).unwrap_or("");
            let mut account = self
                .window
                .get("account")
                .map(String::as_str)
                .unwrap_or("");
            if !account.is_empty() {
                let p = Path::new(account);
                let ok = p.is_absolute()
                    && p.is_dir()
                    && fs::metadata(p)
                        .map(|m| m.uid() == getuid().as_raw())
                        .unwrap_or(false);
                if !ok {
                    account = "";
                    resume.clear();
                }
            }
            if self.own_class() && known.get("launcher").and_then(Value::as_bool).unwrap_or(false) {
                run = vec!["reynard-agent".to_string()];
                if !home_var.is_empty() {
                    run.push(format!("--account-home={account}"));
                }
                run.extend(["--inline".to_string(), "--agent".to_string(), agent.to_string()]);
                otherwise = run.clone();
                if !resume.is_empty() {
                    resume = vec!["--session".to_string()];
                }
            } else {
                if !account.is_empty() && !home_var.is_empty() {
                    run.push("env".to_string());
                    run.push(format!("{home_var}={account}"));
                }
                let base_run = Extras::words_in(known.get("run"));
                if base_run.is_empty() {
                    run.push(agent.to_string());
                } else {
                    run.extend(base_run);
                }
                otherwise = run.clone();
            }
            if !resume.is_empty() {
                let last_idx = resume.len() - 1;
                if resume[last_idx].ends_with('=') {
                    run.extend(resume[..last_idx].iter().cloned());
                    run.push(format!("{}{session}", resume[last_idx]));
                } else {
                    run.extend(resume);
                    run.push(session.to_string());
                }
            }
        } else if !again.is_empty() {
            run = again.clone();
        } else if !name.is_empty() {
            let known = self.extras.programs.get(&name);
            let files_allowed = known
                .and_then(|m| m.get("files"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let base_run = known
                .map(|m| Extras::words_in(m.get("run")))
                .unwrap_or_default();
            if !base_run.is_empty() {
                run = base_run;
            } else {
                run.push(name.clone());
                if files_allowed && let Some(raw) = self.window.get("program") {
                    let folder = self.folder();
                    for path in raw.split('\0').skip(1) {
                        if !path.is_empty() && Path::new(&folder).join(path).is_file() {
                            run.push(path.to_string());
                        }
                    }
                }
            }
        }

        if run.is_empty() {
            return Vec::new();
        }
        let check_name = if !agent.is_empty() { agent } else { &name };
        if run != again && which(check_name).is_none() {
            return Vec::new();
        }

        let mut script = "\"$@\"".to_string();
        if run != otherwise && !otherwise.is_empty() {
            script = format!(
                "began=$SECONDS; \"$@\" || {{ (( SECONDS - began < 5 )) && {}; }}",
                shlex_join(&otherwise)
            );
        }
        if !self.own_class() {
            script.push_str("; exec \"${SHELL:-bash}\"");
        }
        if script == "\"$@\"" {
            run
        } else {
            let mut out = vec!["bash".to_string(), "-c".to_string(), script, "_".to_string()];
            out.extend(run);
            out
        }
    }

    pub fn is_kitty(&self) -> bool {
        if !self.terminal {
            return false;
        }
        let entry_id = self.entry.as_ref().map(|e| e.id.as_str()).unwrap_or("");
        let exe_base = basename(self.window.get("exe").map(String::as_str).unwrap_or(""));
        entry_id == "kitty" || exe_base == "kitty"
    }

    pub fn is_ghostty(&self) -> bool {
        self.terminal
            && self
                .entry
                .as_ref()
                .map(|e| e.id == "com.mitchellh.ghostty")
                .unwrap_or(false)
            && !self.named()
    }

    fn parsed_tabs(&self, entries: &BTreeMap<String, Entry>) -> Vec<(Value, Vec<(Option<i64>, bool, App)>)> {
        let raw = self.window.get("tabs").map(String::as_str).unwrap_or("");
        if raw.is_empty() {
            return Vec::new();
        }
        let Ok(Value::Array(tabs)) = serde_json::from_str::<Value>(raw) else {
            eprintln!("reynard-session: tabs: invalid JSON");
            return Vec::new();
        };
        let paths = Paths::from_env();
        let mut out = Vec::new();
        for tab in tabs {
            let Some(panes) = tab.get("panes").and_then(Value::as_array) else {
                eprintln!("reynard-session: tabs: missing panes array");
                return Vec::new();
            };
            let mut built_panes = Vec::new();
            for p in panes {
                let Some(obj) = p.as_object() else {
                    eprintln!("reynard-session: tabs: pane is not an object");
                    return Vec::new();
                };
                let mut pw = BTreeMap::new();
                pw.insert("class".to_string(), self.cls.clone());
                pw.insert(
                    "exe".to_string(),
                    self.window.get("exe").cloned().unwrap_or_default(),
                );
                for key in ["folder", "program", "agent", "conversation", "account", "command", "dared"] {
                    if let Some(v) = obj.get(key) {
                        let s = v.as_str().map(str::to_string).unwrap_or_else(|| v.to_string());
                        pw.insert(key.to_string(), s);
                    }
                }
                let pane_app = App::build(
                    &pw,
                    self.entry.as_ref(),
                    &paths,
                    &self.extras,
                    &self.rules,
                    entries,
                    self.too_soon,
                );
                let id = obj.get("id").and_then(Value::as_i64);
                let active = obj.get("active").and_then(Value::as_bool).unwrap_or(false);
                built_panes.push((id, active, pane_app));
            }
            if !built_panes.is_empty() {
                out.push((tab, built_panes));
            }
        }
        out
    }

    pub fn in_ghostty(&self, tabs: &[(Value, Vec<(Option<i64>, bool, App)>)]) -> Vec<String> {
        let mark = self.window.get("address").map(String::as_str).unwrap_or("");
        let mut others = Vec::new();
        for (_, panes) in tabs.iter().skip(1) {
            let pane = &panes[0].2;
            let inside = {
                let i = pane.inside();
                if i.is_empty() {
                    vec!["bash".to_string(), "-c".to_string(), "exec \"${SHELL:-bash}\"".to_string()]
                } else {
                    i
                }
            };
            let mut there = vec![
                "env".to_string(),
                format!("{MARK}={mark}"),
                "bash".to_string(),
                "-c".to_string(),
                "cd -- \"$1\"; shift; exec \"$@\"".to_string(),
                "_".to_string(),
                pane.folder(),
            ];
            there.extend(inside);
            others.push(format!(
                "ghostty +new-tab --surface-id=\"$GHOSTTY_SURFACE_ID\" -e {} >/dev/null 2>&1",
                shlex_join(&there)
            ));
        }
        let first = &tabs[0].1[0].2;
        let run = first.inside();
        let mut parts = vec![format!("export {MARK}={}", shlex_quote(mark))];
        parts.extend(others);
        let tail = if run.is_empty() {
            "exec \"${SHELL:-bash}\"".to_string()
        } else {
            format!("exec {}", shlex_join(&run))
        };
        let script = format!("{}; {tail}", parts.join("; "));
        let told = vec![
            format!("--working-directory={}", first.folder()),
            "-e".to_string(),
            "bash".to_string(),
            "-c".to_string(),
            script,
        ];
        let mut out = vec![
            "bash".to_string(),
            "-c".to_string(),
            format!("ghostty +new-window \"$@\" || exec {} \"$@\"", shlex_join(&self.plain())),
            "_".to_string(),
        ];
        out.extend(told);
        out
    }

    pub fn in_kitty(&self, tabs: &[(Value, Vec<(Option<i64>, bool, App)>)]) -> Result<Vec<String>, String> {
        let mut lines: Vec<String> = Vec::new();
        for (number, (tab, built_panes)) in tabs.iter().enumerate() {
            lines.push("new_tab".to_string());
            if let Some(layout) = tab.get("layout").and_then(Value::as_str)
                && LOWER_ALPHA_RE.is_match(layout)
            {
                lines.push(format!("layout {layout}"));
            }
            let mut panes: BTreeMap<i64, &App> = BTreeMap::new();
            let mut order: Vec<i64> = Vec::new();
            for (idx, (id_opt, _, app)) in built_panes.iter().enumerate() {
                let id = id_opt.unwrap_or(-(idx as i64) - 1);
                panes.insert(id, app);
                order.push(id);
            }

            fn first_pane(node: &Value, depth: usize) -> Option<i64> {
                if depth > 64 {
                    return None;
                }
                if let Some(id) = node.as_i64() {
                    return Some(id);
                }
                first_pane(node.get("one")?, depth + 1)
            }

            fn launch_line(panes: &mut BTreeMap<i64, &App>, pane_id: i64, extra: &[String]) -> Result<String, String> {
                let app = panes
                    .remove(&pane_id)
                    .ok_or_else(|| format!("unknown pane id {pane_id}"))?;
                let mut cmd = vec!["launch".to_string()];
                cmd.extend(extra.iter().cloned());
                cmd.push("--var".to_string());
                cmd.push(format!("reynard_pane={pane_id}"));
                let folder = app.folder();
                if !folder.contains('$') {
                    cmd.push(format!("--cwd={folder}"));
                }
                cmd.extend(app.inside());
                Ok(shlex_join(&cmd))
            }

            fn emit_splits(
                lines: &mut Vec<String>,
                panes: &mut BTreeMap<i64, &App>,
                node: &Value,
                depth: usize,
            ) -> Result<(), String> {
                if depth > 64 {
                    return Err("split nesting too deep".to_string());
                }
                let Some(obj) = node.as_object() else {
                    return Ok(());
                };
                let (Some(one), Some(two)) = (obj.get("one"), obj.get("two")) else {
                    return Ok(());
                };
                let p1 = first_pane(one, 0).ok_or_else(|| "invalid split first pane".to_string())?;
                let p2 = first_pane(two, 0).ok_or_else(|| "invalid split second pane".to_string())?;
                lines.push(format!("focus_matching_window var:reynard_pane={p1}"));
                let share_f = obj.get("share").and_then(Value::as_f64).unwrap_or(0.5);
                let share = (100.0 * (1.0 - share_f)).round().clamp(5.0, 95.0) as i64;
                let across = obj.get("across").and_then(Value::as_bool).unwrap_or(true);
                let loc = if across { "vsplit" } else { "hsplit" };
                lines.push(launch_line(
                    panes,
                    p2,
                    &[format!("--location={loc}"), format!("--bias={share}")],
                )?);
                emit_splits(lines, panes, one, depth + 1)?;
                emit_splits(lines, panes, two, depth + 1)?;
                Ok(())
            }

            if let Some(splits) = tab.get("splits").filter(|v| v.is_object()) {
                let p0 = first_pane(splits, 0).ok_or_else(|| "invalid split root".to_string())?;
                lines.push(launch_line(&mut panes, p0, &[])?);
                emit_splits(&mut lines, &mut panes, splits, 0)?;
            }
            for id in order {
                if panes.contains_key(&id) {
                    lines.push(launch_line(&mut panes, id, &[])?);
                }
            }
            for (id_opt, active, _) in built_panes {
                if *active && let Some(id) = id_opt {
                    lines.push(format!("focus_matching_window var:reynard_pane={id}"));
                }
            }
            let _ = number;
        }
        for (number, (tab, _)) in tabs.iter().enumerate() {
            if tab.get("active").and_then(Value::as_bool).unwrap_or(false) {
                lines.push(format!("focus_tab {number}"));
            }
        }
        if lines.iter().any(|l| l.contains('\n') || l.contains('\r')) {
            return Err("a name with a line break in it".to_string());
        }
        let addr = self.window.get("address").map(String::as_str).unwrap_or("");
        let tail = if addr.len() > 16 {
            &addr[addr.len() - 16..]
        } else {
            addr
        };
        let path = self
            .runtime
            .join(format!("reynard-kitty-{}-{tail}.session", std::process::id()));
        let fd = openat(
            CWD,
            &path,
            OFlags::WRONLY | OFlags::CREATE | OFlags::TRUNC | OFlags::NOFOLLOW | OFlags::CLOEXEC,
            Mode::from_raw_mode(0o600),
        )
        .map_err(|e| e.to_string())?;
        let mut f = File::from(fd);
        let content = format!("{}\n", lines.join("\n"));
        f.write_all(content.as_bytes()).map_err(|e| e.to_string())?;
        let mut cmd = self.plain();
        cmd.push("--session".to_string());
        cmd.push(path.to_string_lossy().into_owned());
        Ok(cmd)
    }

    pub fn plain(&self) -> Vec<String> {
        if !self.url.is_empty() {
            return vec!["reynard-launch-webapp".to_string(), self.url.clone()];
        }
        let again = self.again();
        if self.entry.is_none() && !again.is_empty() {
            let mut out = vec!["env".to_string(), "-C".to_string(), self.folder()];
            out.extend(again);
            return out;
        }
        let loose = self.loose();
        if !loose.is_empty() {
            return vec![loose];
        }
        let mut cmd = self
            .entry
            .as_ref()
            .map(|e| e.command(&[], false))
            .unwrap_or_default();
        if self.named()
            && let Some(ref e) = self.entry
        {
            cmd.extend(e.option_args("TerminalArgAppId", &self.cls));
        }
        cmd
    }

    pub fn command(&self, entries: &BTreeMap<String, Entry>) -> Vec<String> {
        if !self.url.is_empty() || !self.loose().is_empty() || self.entry.is_none() {
            return self.plain();
        }
        if self.terminal {
            let tabs = if self.is_kitty() || self.is_ghostty() {
                self.parsed_tabs(entries)
            } else {
                Vec::new()
            };
            if self.is_ghostty() {
                if tabs.is_empty() {
                    let single = vec![(Value::Null, vec![(None, false, self.clone())])];
                    return self.in_ghostty(&single);
                }
                return self.in_ghostty(&tabs);
            }
            if !tabs.is_empty() {
                match self.in_kitty(&tabs) {
                    Ok(cmd) => return cmd,
                    Err(e) => eprintln!("reynard-session: tabs: {e}"),
                }
            }
            let mut cmd = self.plain();
            if let Some(ref e) = self.entry {
                cmd.extend(e.option_args("TerminalArgDir", &self.folder()));
                let run = self.inside();
                if !run.is_empty() {
                    let exec_flag = e.option_flag("TerminalArgExec");
                    cmd.push(if exec_flag.is_empty() {
                        "-e".to_string()
                    } else {
                        exec_flag.to_string()
                    });
                    cmd.extend(run);
                }
            }
            return cmd;
        }
        let again = self.again();
        if !again.is_empty() && !self.new_window {
            let mut out = vec!["env".to_string(), "-C".to_string(), self.folder()];
            out.extend(again);
            return out;
        }
        let files: Vec<String> = if self.id == "stash" {
            vec![self.folder()]
        } else {
            self.window
                .get("files")
                .map(|s| {
                    s.split('\0')
                        .filter(|p| !p.is_empty() && Path::new(p).is_file())
                        .map(str::to_string)
                        .collect()
                })
                .unwrap_or_default()
        };
        let entry = self.entry.as_ref().unwrap();
        if self.new_window && files.is_empty() && !entry.new_window.is_empty() {
            return entry.command(&[], true);
        }
        let mut cmd = entry.command(if entry.takes_files() { &files } else { &[] }, false);
        if !self.chromium.is_empty() {
            let profile = open_profile(&self.profiles());
            cmd.push("--restore-last-session".to_string());
            if !profile.is_empty() {
                cmd.push(format!("--profile-directory={profile}"));
            }
        }
        cmd
    }

    pub fn profiles(&self) -> PathBuf {
        let own = self
            .entry
            .as_ref()
            .map(|e| PathBuf::from(format!("{}/.var/app/{}", self.home, e.id)));
        if !self.firefox.is_empty() {
            let newer = self.firefox.trim_start_matches('.');
            let mut known = Vec::new();
            if let Some(ref o) = own {
                known.push(o.join(&self.firefox));
                known.push(o.join(format!("config/{newer}")));
            }
            known.push(PathBuf::from(format!("{}/{}", self.home, self.firefox)));
            known.push(self.config.join(newer));
            return known
                .iter()
                .find(|p| p.join("profiles.ini").is_file())
                .cloned()
                .unwrap_or_else(|| known.remove(0));
        }
        if let Some(o) = own
            && o.is_dir()
        {
            return o.join(format!("config/{}", self.chromium));
        }
        self.config.join(&self.chromium)
    }

    pub fn prepare(&self) -> Result<(), String> {
        if !self.firefox.is_empty() {
            resume_firefox(self)?;
        } else if !self.chromium.is_empty() {
            ended_well(self)?;
        }
        Ok(())
    }
}

pub fn is_closed(app: &App, lock: &Path) -> bool {
    if let Some(ref e) = app.entry {
        let needle = format!("/app-flatpak-{}-", e.id);
        if let Ok(entries) = fs::read_dir("/proc") {
            for ent in entries.flatten() {
                if let Ok(pid) = ent.file_name().to_string_lossy().parse::<u32>()
                    && proc_read(pid, "cgroup").contains(&needle)
                {
                    return false;
                }
            }
        }
    }
    let target = match fs::read_link(lock) {
        Ok(t) => t,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return true,
        Err(_) => return false,
    };
    let locked_mtime = match fs::symlink_metadata(lock)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
    {
        Some(d) => d.as_secs_f64(),
        None => return false,
    };
    let target_s = target.to_string_lossy();
    let pid_s = target_s.rsplit(['-', '+']).next().unwrap_or("");
    let Ok(pid) = pid_s.parse::<u32>() else {
        return false;
    };
    if lock.to_string_lossy().contains("/.var/app/") {
        return true;
    }
    proc_started_after(pid, locked_mtime)
}

pub fn open_profile(folder: &Path) -> String {
    let Ok(bytes) = read_plain(&folder.join("Local State")) else {
        return String::new();
    };
    let Ok(val) = serde_json::from_slice::<Value>(&bytes) else {
        return String::new();
    };
    let Some(prof) = val.get("profile").and_then(Value::as_object) else {
        return String::new();
    };
    let opened: Vec<&str> = prof
        .get("last_active_profiles")
        .and_then(Value::as_array)
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default();
    let last = prof.get("last_used").and_then(Value::as_str).unwrap_or("");
    let chosen = if (!last.is_empty() && opened.contains(&last)) || opened.is_empty() {
        last
    } else {
        opened[0]
    };
    if !chosen.is_empty() && !chosen.contains('/') && folder.join(chosen).is_dir() {
        chosen.to_string()
    } else {
        String::new()
    }
}

pub fn ended_well(app: &App) -> Result<(), String> {
    let folder = app.profiles();
    let profile = open_profile(&folder);
    if profile.is_empty() || !is_closed(app, &folder.join("SingletonLock")) {
        return Ok(());
    }
    let path = folder.join(&profile).join("Preferences");
    let old = match read_plain(&path) {
        Ok(b) => b,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(()),
        Err(e) => return Err(e.to_string()),
    };
    let matches = EXIT_TYPE_RE.find_iter(&old).count();
    if matches != 1 {
        return Ok(());
    }
    let new = EXIT_TYPE_RE
        .replace(&old, &b"${1}Normal${2}"[..])
        .into_owned();
    let mut before: Value = serde_json::from_slice(&old).map_err(|e| e.to_string())?;
    let mut after: Value = serde_json::from_slice(&new).map_err(|e| e.to_string())?;
    let after_val = after
        .get_mut("profile")
        .and_then(Value::as_object_mut)
        .and_then(|o| o.remove("exit_type"));
    let before_val = before
        .get_mut("profile")
        .and_then(Value::as_object_mut)
        .and_then(|o| o.remove("exit_type"));
    if after_val.and_then(|v| v.as_str().map(str::to_string)).as_deref() != Some("Normal")
        || before_val
            .and_then(|v| v.as_str().map(str::to_string))
            .unwrap_or_default()
            .is_empty()
        || before != after
    {
        return Ok(());
    }
    safe_change(&path, &new, &old).map_err(|e| e.to_string())
}

pub fn resume_firefox(app: &App) -> Result<(), String> {
    let folder = app.profiles();
    let ini_bytes = match read_plain(&folder.join("profiles.ini")) {
        Ok(b) => b,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(()),
        Err(e) => return Err(e.to_string()),
    };
    let ini = String::from_utf8(ini_bytes).map_err(|e| e.to_string())?;
    let mut section = String::new();
    let mut installs = Vec::new();
    let mut defaults: Vec<(bool, String)> = Vec::new();
    let mut cur_path = String::new();
    let mut cur_default = false;
    let flush = |sec: &str, cur_p: &mut String, cur_d: &mut bool, defs: &mut Vec<(bool, String)>| {
        if !sec.is_empty() && !sec.starts_with("Install") && !cur_p.is_empty() {
            defs.push((*cur_d, std::mem::take(cur_p)));
        } else {
            cur_p.clear();
        }
        *cur_d = false;
    };
    for raw in ini.lines() {
        let line = raw.trim();
        if let Some(sec) = line.strip_prefix('[').and_then(|s| s.strip_suffix(']')) {
            flush(&section, &mut cur_path, &mut cur_default, &mut defaults);
            section = sec.to_string();
        } else if let Some((k, v)) = line.split_once('=') {
            let ks = k.trim();
            let vs = v.trim();
            if section.starts_with("Install") && ks == "Default" && !vs.is_empty() {
                installs.push(vs.to_string());
            } else if ks == "Path" {
                cur_path = vs.to_string();
            } else if ks == "Default" && vs == "1" {
                cur_default = true;
            }
        }
    }
    flush(&section, &mut cur_path, &mut cur_default, &mut defaults);

    let chosen = installs
        .into_iter()
        .chain(defaults.into_iter().filter(|(d, _)| *d).map(|(_, p)| p))
        .find(|s| !s.is_empty());
    let Some(rel) = chosen else {
        return Ok(());
    };
    let profile = folder.join(rel);
    let path = profile.join("prefs.js");
    if !path.is_file() || !is_closed(app, &profile.join("lock")) {
        return Ok(());
    }
    let old = read_plain(&path).map_err(|e| e.to_string())?;
    let line = b"user_pref(\"browser.sessionstore.resume_session_once\", true);\n";
    if !old.starts_with(b"// Mozilla User Preferences")
        || !PREFS_END_RE.is_match(&old)
        || old.ends_with(line)
    {
        return Ok(());
    }
    let mut new = old.clone();
    new.extend_from_slice(line);
    safe_change(&path, &new, &old).map_err(|e| e.to_string())
}
